import os, json
from pathlib import Path
from typing import Any
from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse
from fastapi.middleware.cors import CORSMiddleware
from dotenv import load_dotenv
from reportlab.lib.pagesizes import letter, A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.enums import TA_CENTER
from reportlab.lib import colors
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, PageBreak
from reportlab.lib.units import inch
from .db import connect, init_db
from .models import ProjectCreate, EvidenceCreate, BriefCreate, ApprovalRequest

load_dotenv()
app = FastAPI(title="Digital Product AI Studio API", version="0.1.0", description="Approval-based product research and digital product creation MVP")
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_credentials=False, allow_methods=["*"], allow_headers=["*"])

@app.on_event("startup")
def startup(): init_db()

def rowdict(row): return dict(row) if row else None

def get_project(con, pid):
    row = con.execute("SELECT * FROM projects WHERE id=?", (pid,)).fetchone()
    if not row: raise HTTPException(404, "Project not found")
    return row

@app.get("/health")
def health():
    return {"status":"ok", "service":"Digital Product AI Studio", "ai_configured": bool(os.getenv("OPENAI_API_KEY"))}

@app.get("/projects")
def list_projects():
    with connect() as con:
        rows=con.execute("SELECT * FROM projects ORDER BY updated_at DESC, id DESC").fetchall()
        return [rowdict(r) for r in rows]

@app.post("/projects")
def create_project(data: ProjectCreate):
    with connect() as con:
        cur=con.execute("INSERT INTO projects(name,market,product_type,audience) VALUES(?,?,?,?)", (data.name,data.market,data.product_type,data.audience))
        con.commit(); return rowdict(get_project(con,cur.lastrowid))

@app.get("/projects/{project_id}")
def project_detail(project_id:int):
    with connect() as con:
        p=rowdict(get_project(con,project_id))
        p["evidence"]=[rowdict(r) for r in con.execute("SELECT * FROM evidence WHERE project_id=? ORDER BY id DESC",(project_id,)).fetchall()]
        return p

@app.post("/projects/{project_id}/evidence")
def add_evidence(project_id:int, data:EvidenceCreate):
    with connect() as con:
        p=get_project(con,project_id)
        cur=con.execute("INSERT INTO evidence(project_id,source_url,source_title,notes,demand_signal,competition_signal) VALUES(?,?,?,?,?,?)", (project_id,str(data.source_url),data.source_title,data.notes,data.demand_signal,data.competition_signal))
        con.execute("UPDATE projects SET updated_at=CURRENT_TIMESTAMP WHERE id=?",(project_id,)); con.commit()
        return rowdict(con.execute("SELECT * FROM evidence WHERE id=?",(cur.lastrowid,)).fetchone())

@app.post("/projects/{project_id}/brief")
def save_brief(project_id:int, data:BriefCreate):
    brief=(f"Buyer problem: {data.problem}\nTarget buyer: {data.buyer}\nDifferentiation: {data.differentiation}\nPrice hypothesis: {data.price_hypothesis or 'Not set'}")
    with connect() as con:
        p=get_project(con,project_id)
        con.execute("UPDATE projects SET brief=?,status='awaiting_approval',updated_at=CURRENT_TIMESTAMP WHERE id=?",(brief,project_id)); con.commit()
        return {"project_id":project_id,"status":"awaiting_approval","brief":brief,"message":"Brief saved. Product creation remains locked until explicit approval."}

@app.post("/projects/{project_id}/approval")
def set_approval(project_id:int, data:ApprovalRequest):
    with connect() as con:
        p=get_project(con,project_id)
        if not p["brief"]: raise HTTPException(400,"Save a product brief before approval")
        status="approved" if data.approved else "research"
        con.execute("UPDATE projects SET status=?,updated_at=CURRENT_TIMESTAMP WHERE id=?",(status,project_id)); con.commit()
        return {"project_id":project_id,"status":status,"message":"Approved. Draft generation is now available." if data.approved else "Approval declined. Project returned to research."}

@app.post("/projects/{project_id}/generate-draft")
def generate_draft(project_id:int):
    api_key=os.getenv("OPENAI_API_KEY")
    with connect() as con:
        p=get_project(con,project_id)
        if p["status"] != "approved": raise HTTPException(403,"Approval required before generation")
        if not api_key: raise HTTPException(503,"AI is not configured. Add your own OPENAI_API_KEY to backend/.env. No draft has been fabricated.")
        ev=[rowdict(r) for r in con.execute("SELECT source_url,source_title,notes,demand_signal,competition_signal FROM evidence WHERE project_id=?",(project_id,)).fetchall()]
        if not ev: raise HTTPException(400,"Add at least one research evidence source before generation")
        try:
            from openai import OpenAI
            client=OpenAI(api_key=api_key)
            prompt=f"Create a complete, original digital product draft in structured Markdown. Project: {p['name']}. Market: {p['market']}. Type: {p['product_type']}. Audience: {p['audience']}. Brief: {p['brief']}. Research evidence supplied by user (do not invent additional facts): {json.dumps(ev,ensure_ascii=False)}. Clearly label assumptions. Avoid copyrighted characters, trademark misuse, and unsupported market claims. Include a buyer-ready product, usage instructions and quality checklist."
            resp=client.responses.create(model=os.getenv("OPENAI_MODEL","gpt-4.1-mini"),input=prompt)
            draft=resp.output_text
        except Exception as e:
            raise HTTPException(502,f"AI provider request failed: {str(e)[:300]}")
        con.execute("UPDATE projects SET draft=?,status='draft_ready',updated_at=CURRENT_TIMESTAMP WHERE id=?",(draft,project_id)); con.commit()
        return {"project_id":project_id,"status":"draft_ready","draft":draft}

@app.get("/projects/{project_id}/export/pdf")
def export_pdf(project_id:int, size:str="letter"):
    with connect() as con:
        p=get_project(con,project_id)
        if p["status"] not in ("draft_ready","exported") or not p["draft"]: raise HTTPException(400,"A generated draft is required before PDF export")
        export_dir=Path(os.getenv("EXPORT_DIR","./exports")); export_dir.mkdir(parents=True,exist_ok=True)
        out=export_dir/f"project_{project_id}_{'a4' if size.lower()=='a4' else 'letter'}.pdf"
        pagesize=A4 if size.lower()=="a4" else letter
        styles=getSampleStyleSheet(); styles.add(ParagraphStyle(name="StudioTitle",parent=styles["Title"],textColor=colors.HexColor('#1E6548'),alignment=TA_CENTER,spaceAfter=18))
        story=[Paragraph(p["name"],styles["StudioTitle"]),Paragraph(f"Market: {p['market']} | Format: {p['product_type']}",styles["Normal"]),Spacer(1,18)]
        # Safe plain-text Markdown approximation; export retains readable headings and paragraphs.
        for line in p["draft"].splitlines():
            line=line.strip()
            if not line: story.append(Spacer(1,7)); continue
            if line.startswith("# "): story.append(Paragraph(line[2:],styles["Heading1"]))
            elif line.startswith("## "): story.append(Paragraph(line[3:],styles["Heading2"]))
            elif line.startswith("### "): story.append(Paragraph(line[4:],styles["Heading3"]))
            else:
                safe=line.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;")
                if safe.startswith("- "): safe="• "+safe[2:]
                story.append(Paragraph(safe,styles["BodyText"]))
        SimpleDocTemplate(str(out),pagesize=pagesize,rightMargin=48,leftMargin=48,topMargin=54,bottomMargin=48,title=p["name"]).build(story)
        con.execute("UPDATE projects SET status='exported',updated_at=CURRENT_TIMESTAMP WHERE id=?",(project_id,)); con.commit()
        return {"project_id":project_id,"download_url":f"/projects/{project_id}/download/pdf?size={'a4' if size.lower()=='a4' else 'letter'}","size":size,"message":"PDF created. Use the download URL to retrieve the file."}

@app.get("/projects/{project_id}/download/pdf")
def download_pdf(project_id:int, size:str="letter"):
    with connect() as con:
        p=get_project(con,project_id)
        if p["status"] not in ("draft_ready","exported") or not p["draft"]: raise HTTPException(400,"A generated draft is required before PDF download")
        export_dir=Path(os.getenv("EXPORT_DIR","./exports"))
        out=export_dir/f"project_{project_id}_{'a4' if size.lower()=='a4' else 'letter'}.pdf"
        if not out.exists(): raise HTTPException(404,"PDF not exported yet. Call the export endpoint first.")
        return FileResponse(str(out), media_type="application/pdf", filename=f"digital_product_{project_id}_{size}.pdf")

@app.get("/projects/{project_id}/listing")
def listing_package(project_id:int):
    with connect() as con:
        p=get_project(con,project_id)
        if not p["draft"]: raise HTTPException(400,"Generate a draft first")
        return {"title":p["name"],"description":"Review and edit this listing copy before publishing. Do not claim features that are not present in the exported product.","market":p["market"],"product_type":p["product_type"],"status":"draft_for_review"}
