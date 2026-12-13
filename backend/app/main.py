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
def generate_draft(project_id: int):
    with connect() as con:
        p = get_project(con, project_id)

        if p["status"] != "approved":
            raise HTTPException(403, "Approval required before generation")

        ev = [rowdict(r) for r in con.execute(
            "SELECT source_url,source_title,notes,demand_signal,competition_signal FROM evidence WHERE project_id=?",
            (project_id,)
        ).fetchall()]

        if not ev:
            raise HTTPException(400, "Add at least one research evidence source before generation")

        name = p["name"]
        brief = p["brief"] or ""
        audience = p["audience"] or "General customers"
        market = p["market"] or "Not specified"
        product_type = p["product_type"] or "digital product"

        evidence_text = "\\n".join(
            f"- {item.get('source_title', 'Research source')}: {item.get('notes', '')} "
            f"Demand signal: {item.get('demand_signal', 'Not recorded')}. "
            f"Competition signal: {item.get('competition_signal', 'Not recorded')}."
            for item in ev
        )

        if "christmas" in name.lower() or "quest" in name.lower():
            content = """
## Product contents

1. Cover page
2. Parent and caregiver instructions
3. Christmas Day adventure story
4. Family activity checklist
5. Christmas treasure hunt
6. Picture and word puzzles
7. Christmas colouring activity prompts
8. Family challenge cards
9. Answer key and completion certificate

## Sample activity: Christmas Treasure Hunt

**Instructions:** An adult hides the clue cards in safe, accessible places. Children solve each clue with family members.

**Clue 1:** I keep your drinks and food cool. Find me where the milk stays cold.

**Clue 2:** I am soft and comfortable. You may sit on me to read a story.

**Clue 3:** I help you see outside. Look through me to find your next clue.

**Family challenge:** Name three kind things your family can do for someone today.

## Printable activity pages

**Page: Christmas Memory Challenge**
Write or draw three happy memories:
- A favourite family moment:
- A kind thing someone did:
- Something you are thankful for:

**Page: My Christmas Wish**
Draw or write one wish for your family and one helpful action you can take.

**Page: Completion Certificate**
Awarded to: ____________________
For completing the Christmas Day Quest.
Date: ____________________

## Parent quality checklist

- Check that clues are safe and suitable for the children.
- Print activity pages on standard paper.
- Prepare pencils, crayons and optional small prizes.
- An adult should supervise the treasure hunt.
"""
        else:
            content = """
## Product structure

1. Cover page
2. Welcome and introduction
3. How to use this product
4. Main content section 1
5. Main content section 2
6. Main content section 3
7. Practical worksheets or action steps
8. Review and reflection page
9. Completion checklist

## Draft content

### Introduction
Welcome to this product. It is designed to help the intended audience use the subject in a clear, practical and organised way.

### Section 1: Getting started
Explain the basic idea, prepare the required materials and follow the instructions in order.

### Section 2: Main activities
Provide clear steps, examples and space for the reader to complete each activity.

### Section 3: Practice and review
Repeat the key steps, record results and identify what needs improvement.

### Worksheet
My goal: ____________________
What I need: ____________________
My next step: ____________________
What I learned: ____________________

## Quality checklist
- Check spelling, grammar and page layout.
- Confirm all instructions are understandable.
- Review the content for the intended audience.
- Remove unsupported claims before selling.
"""

        draft = f"""# {name}

**Market:** {market}
**Product type:** {product_type}
**Intended audience:** {audience}

## Product concept
{brief}

## Important research note
This draft uses only the research evidence recorded in the project. It does not verify sales, demand volume, competitor counts or market size.

## Recorded research evidence
{evidence_text}

{content}

## Before publishing
- Review every page and complete any blank fields.
- Check age suitability, spelling and print layout.
- Verify that all content is original and that you have rights to any added images.
- Test the exported PDF before listing it for sale.

**Generation method:** Local template-based draft. No external AI API was used.
"""

        con.execute(
            "UPDATE projects SET draft=?,status='draft_ready',updated_at=CURRENT_TIMESTAMP WHERE id=?",
            (draft, project_id)
        )
        con.commit()

        return {
            "project_id": project_id,
            "status": "draft_ready",
            "draft": draft,
            "generation_method": "local_template"
        }

@app.get("/projects/{project_id}/export/pdf")
def export_pdf(project_id: int, size: str = "letter"):
    with connect() as con:
        p = get_project(con, project_id)
        if p["status"] not in ("draft_ready", "exported") or not p["draft"]:
            raise HTTPException(400, "A generated draft is required before PDF export")

        export_dir = Path(os.getenv("EXPORT_DIR", "./exports"))
        export_dir.mkdir(parents=True, exist_ok=True)
        chosen_size = "a4" if size.lower() == "a4" else "letter"
        out = export_dir / f"project_{project_id}_{chosen_size}.pdf"

        from app.printable import build_quest_pdf
        page_count = build_quest_pdf(out, p["name"], p["market"], chosen_size)

        con.execute(
            "UPDATE projects SET status='exported',updated_at=CURRENT_TIMESTAMP WHERE id=?",
            (project_id,)
        )
        con.commit()

        return {
            "project_id": project_id,
            "download_url": f"/projects/{project_id}/download/pdf?size={chosen_size}",
            "size": chosen_size,
            "pages": page_count,
            "message": "40-page printable PDF created."
        }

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


# Digital Product AI Studio modules
from app.studio import router as studio_router
app.include_router(studio_router)


from fastapi.responses import HTMLResponse as StudioHTMLResponse
from pathlib import Path as StudioPath

@app.get("/studio/app", response_class=StudioHTMLResponse)
def studio_mobile_dashboard():
    page = StudioPath(__file__).with_name("studio_ui.html")
    return StudioHTMLResponse(page.read_text(encoding="utf-8"))


# MULTI_PLATFORM_UPLOAD_ENDPOINTS
from fastapi import Body

SUPPORTED_PLATFORMS = ["Etsy", "Gumroad", "Shopify", "Amazon KDP", "Payhip"]

@app.get("/projects/{project_id}/platforms")
def get_project_platforms(project_id: int):
    with connect() as con:
        get_project(con, project_id)
        rows = con.execute(
            "SELECT platform,selected,status,approved_at FROM project_platforms WHERE project_id=?",
            (project_id,)
        ).fetchall()
        saved = {r["platform"]: dict(r) for r in rows}
        return {"project_id": project_id, "platforms": [
            {"platform": n,
             "selected": bool(saved[n]["selected"]) if n in saved else False,
             "status": saved[n]["status"] if n in saved else "not_selected",
             "approved_at": saved[n]["approved_at"] if n in saved else ""}
            for n in SUPPORTED_PLATFORMS
        ]}

@app.post("/projects/{project_id}/platform-selection")
def save_platform_selection(project_id: int, data: dict = Body(...)):
    selected = data.get("platforms", [])
    if not isinstance(selected, list) or not 1 <= len(selected) <= 5:
        raise HTTPException(400, "Select between 1 and 5 platforms")
    if len(set(selected)) != len(selected) or any(x not in SUPPORTED_PLATFORMS for x in selected):
        raise HTTPException(400, "Invalid or duplicate platform")
    with connect() as con:
        get_project(con, project_id)
        con.execute("UPDATE project_platforms SET selected=0 WHERE project_id=?", (project_id,))
        for name in selected:
            con.execute(
                """INSERT INTO project_platforms(project_id,platform,selected,status)
                VALUES(?,?,1,'connection_required')
                ON CONFLICT(project_id,platform) DO UPDATE SET
                selected=1, updated_at=CURRENT_TIMESTAMP,
                status=CASE WHEN status='uploaded' THEN status ELSE 'connection_required' END""",
                (project_id, name)
            )
        con.commit()
    return {"saved": True, "selected": selected, "count": len(selected)}

@app.post("/projects/{project_id}/platform-upload-approval")
def approve_platform_upload(project_id: int, data: dict = Body(...)):
    if data.get("approved") is not True:
        raise HTTPException(400, "Explicit approval is required")
    with connect() as con:
        get_project(con, project_id)
        rows = con.execute(
            "SELECT platform FROM project_platforms WHERE project_id=? AND selected=1",
            (project_id,)
        ).fetchall()
        selected = [r["platform"] for r in rows]
        if not selected:
            raise HTTPException(400, "Select platforms first")
        con.execute(
            """UPDATE project_platforms SET approved_at=CURRENT_TIMESTAMP,
            status='connection_required',updated_at=CURRENT_TIMESTAMP
            WHERE project_id=? AND selected=1""", (project_id,)
        )
        con.commit()
    return {
        "approval_recorded": True,
        "platforms": [{"platform": n, "status": "connection_required"} for n in selected],
        "message": "Approval saved. No upload was attempted because marketplace API connections are not configured."
    }
