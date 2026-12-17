import os, json
from pathlib import Path
from typing import Any
from fastapi import FastAPI, HTTPException, Request, Body
from fastapi.responses import FileResponse, JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from dotenv import load_dotenv
from reportlab.lib.pagesizes import letter, A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.enums import TA_CENTER
from reportlab.lib import colors
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, PageBreak
from reportlab.lib.units import inch
from .db import connect, init_db
from .auth import verify_supabase_user, is_owner
from .models import ProjectCreate, EvidenceCreate, BriefCreate, ApprovalRequest

load_dotenv()
app = FastAPI(title="Digital Product AI Studio API", version="0.1.0", description="Approval-based product research and digital product creation MVP")
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_credentials=False, allow_methods=["*"], allow_headers=["*"])



@app.middleware("http")
async def owner_only_middleware(request: Request, call_next):
    path = request.url.path

    if request.method == "OPTIONS" or path in {"/health", "/studio/health"}:
        return await call_next(request)

    authorization = request.headers.get("authorization", "")
    if not authorization.lower().startswith("bearer "):
        return JSONResponse(
            {"detail": "Login required."},
            status_code=401
        )

    token = authorization.split(" ", 1)[1].strip()

    try:
        user = await verify_supabase_user(token)
    except HTTPException as exc:
        return JSONResponse(
            {"detail": exc.detail},
            status_code=exc.status_code
        )

    request.state.supabase_user = user

    if path != "/auth/me" and not is_owner(user):
        return JSONResponse(
            {"detail": "Private app: owner access only."},
            status_code=403
        )

    return await call_next(request)

@app.on_event("startup")
def startup(): init_db()

def rowdict(row): return dict(row) if row else None

def get_project(con, pid):
    row = con.execute("SELECT * FROM projects WHERE id=?", (pid,)).fetchone()
    if not row: raise HTTPException(404, "Project not found")
    return row

@app.get("/health")
def health():
    return {"status":"ok", "service":"Digital Product AI Studio", "ai_configured": bool(os.getenv("GEMINI_API_KEY") or os.getenv("OPENAI_API_KEY"))}



@app.get("/auth/me")
async def auth_me(request: Request):
    user = request.state.supabase_user
    return {
        "id": user.get("id"),
        "email": user.get("email"),
        "is_owner": is_owner(user),
    }

@app.get("/projects")
def list_projects():
    with connect() as con:
        rows=con.execute("SELECT * FROM projects ORDER BY updated_at DESC, id DESC").fetchall()
        return [rowdict(r) for r in rows]

@app.post("/projects")
def create_project(data: ProjectCreate):
    with connect() as con:
        cur=con.execute("INSERT INTO projects(name,market,product_type,audience,custom_instructions) VALUES(?,?,?,?,?)", (data.name,data.market,data.product_type,data.audience,data.custom_instructions))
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
        con.execute("UPDATE projects SET brief=?,custom_instructions=?,status='awaiting_approval',updated_at=CURRENT_TIMESTAMP WHERE id=?",(brief,data.custom_instructions,project_id)); con.commit()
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
def generate_draft(project_id: int, data: dict | None = Body(default=None)):
    data = data or {}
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

        custom_instructions = str(
            data.get("custom_instructions") or p["custom_instructions"] or ""
        ).strip()[:10000]

        con.execute(
            "UPDATE projects SET custom_instructions=? WHERE id=?",
            (custom_instructions, project_id)
        )
        con.commit()

        from .studio import ask_ai

        ai_prompt = f"""
Create a complete, original, professionally structured digital product.

Product name: {name}
Product type: {product_type}
Target audience: {audience}
Market: {market}
Approved product brief:
{brief}

Research evidence supplied by the user:
{evidence_text}

Additional instructions from the user:
{custom_instructions or 'None supplied'}

Return valid JSON with exactly this field:
{{
  "product_content": "Complete product content in Markdown"
}}

Requirements:
- Produce substantive, usable content, not an outline or generic template.
- Match the product type, audience, market and approved brief.
- Include practical sections, examples and activities where appropriate.
- Do not invent sales figures, demand volumes, competitor counts or market statistics.
- Do not claim that external facts were independently verified.
- Make the content original and suitable for human review before sale.
"""

        ai_result = ask_ai(ai_prompt, 12000)
        if not isinstance(ai_result, dict):
            raise HTTPException(502, "AI returned an invalid product draft")

        content = ai_result.get("product_content")
        if not isinstance(content, str) or len(content.strip()) < 300:
            raise HTTPException(502, "AI product content was incomplete. Nothing was saved.")

        draft = f"""# {name}

**Market:** {market}
**Product type:** {product_type}
**Intended audience:** {audience}

## Approved product concept
{brief}

## Research evidence supplied
{evidence_text}

## AI-generated product content

{content.strip()}

## Before publishing
- Review every page and complete any blank fields.
- Check age suitability, spelling and print layout.
- Verify facts and confirm rights to any added images.
- Test the exported PDF before listing it for sale.

**Generation method:** OpenAI AI generation. Human review required.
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
            "generation_method": "openai"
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
        out = export_dir / f"project_{project_id}_ai_{chosen_size}.pdf"

        from app.printable import build_ai_product_pdf
        page_count = build_ai_product_pdf(
            out, p["name"], p["market"], chosen_size, p["draft"]
        )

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
            "message": "AI-generated product PDF created."
        }


@app.get("/projects/{project_id}/download/pdf")
def download_pdf(project_id: int, size: str = "letter"):
    with connect() as con:
        p = get_project(con, project_id)
        if p["status"] not in ("draft_ready", "exported") or not p["draft"]:
            raise HTTPException(400, "A generated draft is required before PDF download")

        chosen_size = "a4" if size.lower() == "a4" else "letter"
        export_dir = Path(os.getenv("EXPORT_DIR", "./exports"))
        out = export_dir / f"project_{project_id}_ai_{chosen_size}.pdf"
        if not out.exists():
            raise HTTPException(404, "AI PDF not exported yet. Call the export endpoint first.")

        return FileResponse(
            str(out), media_type="application/pdf",
            filename=f"digital_empire_product_{project_id}_{chosen_size}.pdf"
        )


@app.get("/projects/{project_id}/listing")
def listing_package(project_id:int):
    with connect() as con:
        p=get_project(con,project_id)
        if not p["draft"]: raise HTTPException(400,"Generate a draft first")
        return {"title":p["name"],"description":"Review and edit this listing copy before publishing. Do not claim features that are not present in the exported product.","market":p["market"],"product_type":p["product_type"],"status":"draft_for_review"}


# Digital Product AI Studio modules
from .studio import router as studio_router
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
