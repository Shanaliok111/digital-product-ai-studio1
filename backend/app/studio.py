import logging
logger = logging.getLogger(__name__)
import os
import json
import uuid
import re
from pathlib import Path
from datetime import datetime, timezone

from dotenv import load_dotenv
from fastapi import APIRouter, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from google import genai

from reportlab.lib.pagesizes import letter
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib import colors
from reportlab.lib.units import inch
from reportlab.platypus import (
    SimpleDocTemplate, Paragraph, Spacer, PageBreak
)
from xml.sax.saxutils import escape

BASE = Path(__file__).resolve().parents[1]
EXPORTS = BASE / "exports"
EXPORTS.mkdir(exist_ok=True)

load_dotenv(BASE / ".env")

router = APIRouter(prefix="/studio", tags=["AI Studio"])


_GEMINI_CLIENT = None

def gemini_client():
    global _GEMINI_CLIENT
    key = os.getenv("GEMINI_API_KEY")
    if not key:
        raise HTTPException(503, "GEMINI_API_KEY is not configured")
    if _GEMINI_CLIENT is None:
        _GEMINI_CLIENT = genai.Client(api_key=key)
    return _GEMINI_CLIENT


def gemini_model():
    return os.getenv("GEMINI_MODEL", "gemini-3.5-flash-lite")



def ask_ai(prompt, max_tokens=7000):
    try:
        response = gemini_client().models.generate_content(
            model=gemini_model(),
            contents=prompt,
            config={
                "system_instruction": (
                    "You are an expert digital publishing and market research assistant. "
                    "Return valid JSON only. Never invent verified sales figures, "
                    "live search volume, or competitor statistics."
                ),
                "response_mime_type": "application/json",
                "max_output_tokens": max_tokens,
                "temperature": 0.7,
            },
        )
        if not response.text:
            raise ValueError("Gemini returned an empty response")
        return json.loads(response.text)
    except HTTPException:
        raise
    except Exception as exc:
        logger.exception(
            "Gemini generation failed (type=%s code=%s)",
            type(exc).__name__, getattr(exc, "code", None)
        )
        raise HTTPException(502, f"Gemini generation failed: {type(exc).__name__}")



class HuntRequest(BaseModel):
    niche: str = Field(min_length=2, max_length=300)
    market: str = "USA and UK"
    audience: str = "All ages"
    count: int = Field(default=5, ge=1, le=10)
    budget: str = "Zero budget"


class EbookRequest(BaseModel):
    title: str = Field(min_length=2, max_length=180)
    topic: str = Field(min_length=5, max_length=1500)
    audience: str = "General readers"
    language: str = "English"
    chapters: int = Field(default=8, ge=3, le=15)


@router.get("/health")
def studio_health():
    return {
        "status": "ok",
        "module": "Digital Product AI Studio",
        "product_hunter": True,
        "ebook_creator": True,
        "pdf_export": True,
        "ai_configured": bool(os.getenv("GEMINI_API_KEY"))
    }


@router.post("/product-hunt")
def product_hunt(data: HuntRequest):
    prompt = f"""
Research digital product opportunities for:
Niche: {data.niche}
Markets: {data.market}
Audience: {data.audience}
Number of ideas: {data.count}
Budget: {data.budget}

Return JSON with:
market_overview, ideas, research_method, validation_checklist.

Each idea must contain:
name, product_type, target_customer, customer_problem,
demand_assessment, competition_assessment, suggested_price_usd,
differentiation, production_cost_estimate, launch_strategy,
validation_steps.

Compare USA and UK where relevant.
Use qualitative estimates, not fabricated statistics.
Clearly identify assumptions and information requiring live validation.
Prefer products that can be created with free tools.
"""
    result = ask_ai(prompt, 5000)
    result["market"] = data.market
    result["generated_at"] = datetime.now(timezone.utc).isoformat()
    result["research_notice"] = (
        "AI-generated opportunity analysis, not verified live sales "
        "or search-volume data. Validate demand and competitor prices "
        "before investing or publishing."
    )
    return result




def build_local_ebook(data):
    """Free template-based eBook; not AI-generated content."""
    titles = [
        "Understanding the Topic",
        "Planning and Preparation",
        "Essential Ideas and Resources",
        "Practical Activities and Examples",
        "Creative Methods and Approaches",
        "Common Mistakes and Solutions",
        "A Step-by-Step Action Plan",
        "Final Checklist and Next Steps",
        "Extra Tips and Helpful Ideas",
        "Putting Your Knowledge into Practice",
        "Review and Improvement",
        "Your Personal Action Plan",
        "Useful Resources",
        "Frequently Asked Questions",
        "Conclusion and Future Goals"
    ]

    chapters = []
    for i in range(data.chapters):
        heading = titles[i % len(titles)]
        content = (
            f"This chapter explores {heading.lower()} in relation to "
            f"{data.topic}. It is designed as a practical starting point "
            f"for {data.audience}.\n\n"
            f"Begin by defining what you want to achieve. Write down the "
            f"main goal, the resources available to you, and any limits "
            f"on your time or budget. Divide the work into smaller tasks "
            f"that can be completed one at a time.\n\n"
            f"Next, apply the ideas to your own situation. Compare possible "
            f"approaches, choose the simplest suitable method, and record "
            f"what happens. Use real examples from your own experience "
            f"where possible.\n\n"
            f"Finally, review your progress. Identify what worked, what "
            f"needs improvement, and the next practical action. Adapt "
            f"the steps to your circumstances rather than treating this "
            f"general guide as professional or verified advice."
        )
        chapters.append({
            "title": f"{i + 1}. {heading}",
            "content": content
        })

    return {
        "title": data.title,
        "introduction": (
            f"Welcome to {data.title}. This starter guide covers "
            f"{data.topic} for {data.audience}. Use it as a framework, "
            "adapt the activities to your needs, and verify important "
            "information before making decisions or publishing."
        ),
        "chapters": chapters,
        "conclusion": (
            "Review the ideas in this guide and select the steps most "
            "relevant to your goals. Progress comes from applying, "
            "reviewing, and improving your approach."
        ),
        "key_takeaways": [
            "Set a clear and realistic goal.",
            "Break large tasks into manageable steps.",
            "Choose resources that fit your budget.",
            "Review progress and improve your approach.",
            "Verify important facts before publishing."
        ],
        "disclaimer": "This is a locally generated starter template."
    }

@router.post("/ebook")
def create_ebook(data: EbookRequest):
    prompt = f"""
Create a useful, original, professionally structured eBook.

Title: {data.title}
Topic: {data.topic}
Audience: {data.audience}
Language: {data.language}
Chapters: {data.chapters}

Return JSON:
{{
 "title": "...",
 "subtitle": "...",
 "description": "...",
 "introduction": "...",
 "chapters": [
   {{"heading": "...", "content": "..."}}
 ],
 "conclusion": "...",
 "key_takeaways": ["..."],
 "disclaimer": "..."
}}

Create exactly {data.chapters} substantive chapters.
Use practical explanations and examples.
Avoid filler, repetition and unsupported claims.
Make the content original and suitable for a paid digital product.
"""
    book = ask_ai(prompt, 12000)

    if not isinstance(book, dict):
        raise HTTPException(502, "AI returned an invalid eBook response")

    chapters = book.get("chapters")
    if not isinstance(chapters, list) or len(chapters) != data.chapters:
        raise HTTPException(
            502,
            f"AI must return exactly {data.chapters} chapters. Nothing was saved."
        )

    for index, chapter in enumerate(chapters, 1):
        if not isinstance(chapter, dict):
            raise HTTPException(502, f"AI chapter {index} has an invalid format")
        heading = chapter.get("heading")
        content = chapter.get("content")
        if not isinstance(heading, str) or not heading.strip():
            raise HTTPException(502, f"AI chapter {index} has no heading")
        if not isinstance(content, str) or len(content.strip()) < 100:
            raise HTTPException(502, f"AI chapter {index} is incomplete")

    for field in ("title", "introduction", "conclusion"):
        if not isinstance(book.get(field), str) or not book[field].strip():
            raise HTTPException(502, f"AI eBook is missing valid {field} content")

    if not isinstance(book.get("key_takeaways"), list):
        raise HTTPException(502, "AI eBook key takeaways are invalid")

    generation_mode = "ai"

    ebook_id = uuid.uuid4().hex[:12]
    filename = f"ebook_{ebook_id}.pdf"
    pdf_path = EXPORTS / filename

    styles = getSampleStyleSheet()
    styles.add(ParagraphStyle(
        name="BookTitle", parent=styles["Title"],
        fontSize=25, leading=32, textColor=colors.HexColor("#14532D"),
        alignment=1, spaceAfter=22
    ))
    styles.add(ParagraphStyle(
        name="BookHeading", parent=styles["Heading1"],
        fontSize=17, leading=23, textColor=colors.HexColor("#166534"),
        spaceBefore=12, spaceAfter=14
    ))
    styles.add(ParagraphStyle(
        name="BookText", parent=styles["BodyText"],
        fontSize=10.5, leading=16, spaceAfter=10
    ))

    story = [
        Spacer(1, 1.3 * inch),
        Paragraph(escape(str(book.get("title", data.title))), styles["BookTitle"]),
        Paragraph(escape(str(book.get("subtitle", "")), ), styles["Heading2"]),
        Spacer(1, 0.4 * inch),
        Paragraph("DIGITAL EMPIRE", styles["Heading2"]),
        PageBreak(),
        Paragraph("Contents", styles["BookHeading"])
    ]

    for i, chapter in enumerate(book["chapters"], 1):
        heading = str(chapter.get("heading", f"Chapter {i}"))
        story.append(Paragraph(
            f"{i}. {escape(heading)}", styles["BookText"]
        ))

    story.append(PageBreak())
    story.append(Paragraph("Introduction", styles["BookHeading"]))
    story.append(Paragraph(
        escape(str(book.get("introduction", ""))).replace("\n", "<br/>"),
        styles["BookText"]
    ))

    for i, chapter in enumerate(book["chapters"], 1):
        story.append(PageBreak())
        story.append(Paragraph(
            f"Chapter {i}: {escape(str(chapter.get('heading', '')))}",
            styles["BookHeading"]
        ))
        content = str(chapter.get("content", ""))
        for paragraph in content.split("\n"):
            if paragraph.strip():
                story.append(Paragraph(
                    escape(paragraph), styles["BookText"]
                ))

    story.append(PageBreak())
    story.append(Paragraph("Conclusion", styles["BookHeading"]))
    story.append(Paragraph(
        escape(str(book.get("conclusion", ""))).replace("\n", "<br/>"),
        styles["BookText"]
    ))

    story.append(Spacer(1, 20))
    story.append(Paragraph("Key Takeaways", styles["BookHeading"]))
    for item in book.get("key_takeaways", []):
        story.append(Paragraph(
            "• " + escape(str(item)), styles["BookText"]
        ))

    doc = SimpleDocTemplate(
        str(pdf_path), pagesize=letter,
        rightMargin=55, leftMargin=55,
        topMargin=55, bottomMargin=55,
        title=data.title, author="Digital Empire"
    )
    doc.build(story)

    # Save editable structured book content
    json_path = EXPORTS / f"ebook_{ebook_id}.json"
    json_path.write_text(
        json.dumps(book, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )

    return {
        "status": "success",
        "ebook_id": ebook_id,
        "title": book.get("title", data.title),
        "chapters": len(book["chapters"]),
        "pdf": f"/studio/ebooks/{ebook_id}/download",
        "content_file": json_path.name,
        "generation_mode": generation_mode,
        "approval_required": True,
        "message": "Review the eBook before publishing."
    }


@router.get("/ebooks/{ebook_id}/download")
def download_ebook(ebook_id: str):
    if not re.fullmatch(r"[a-f0-9]{12}", ebook_id):
        raise HTTPException(400, "Invalid eBook ID")

    path = EXPORTS / f"ebook_{ebook_id}.pdf"
    if not path.is_file():
        raise HTTPException(404, "eBook PDF not found")

    return FileResponse(
        path,
        media_type="application/pdf",
        filename=f"Digital_Empire_eBook_{ebook_id}.pdf"
    )



# Guided chat intake. This is rule-based; it does not claim to be AI.
class ChatGuideRequest(BaseModel):
    step: str = "start"
    message: str = Field(min_length=1, max_length=1500)
    context: dict = Field(default_factory=dict)


@router.post("/chat")
def guided_chat(data: ChatGuideRequest):
    step = data.step.strip().lower()
    message = data.message.strip()
    context = dict(data.context or {})

    if step == "start":
        return {
            "reply": "Aap kis digital product ka idea banana chahte hain? Misal: Christmas activity book, ebook, planner ya printable.",
            "next_step": "idea",
            "context": context,
            "ready_for_review": False
        }

    if step == "idea":
        context["idea"] = message
        return {
            "reply": "Aap kis market ko target karna chahte hain: USA, UK ya dono?",
            "next_step": "market",
            "choices": ["USA", "UK", "Both"],
            "context": context,
            "ready_for_review": False
        }

    if step == "market":
        value = message.lower()
        if "both" in value or ("usa" in value and "uk" in value):
            context["market"] = "Both"
        elif "uk" in value:
            context["market"] = "UK"
        else:
            context["market"] = "USA"
        return {
            "reply": "Product ki type kya hogi: ebook, printable, planner, workbook ya bundle?",
            "next_step": "product_type",
            "choices": ["ebook", "printable", "planner", "workbook", "bundle"],
            "context": context,
            "ready_for_review": False
        }

    if step == "product_type":
        value = message.lower()
        allowed = ["ebook", "printable", "planner", "workbook", "bundle"]
        selected = next((x for x in allowed if x in value), None)
        context["product_type"] = selected or "printable"
        return {
            "reply": "Is product ko kaun khareedega? Apna target buyer ya audience batayein. Misal: parents, teachers, children ya adults.",
            "next_step": "audience",
            "context": context,
            "ready_for_review": False
        }

    if step == "audience":
        context["audience"] = message
        return {
            "reply": "Product kis zaban mein banana hai? Misal: English, Urdu ya Roman Urdu.",
            "next_step": "language",
            "context": context,
            "ready_for_review": False
        }

    if step == "language":
        context["language"] = message
        summary = (
            f"Idea: {context.get('idea', '')}\n"
            f"Market: {context.get('market', 'USA')}\n"
            f"Product type: {context.get('product_type', 'printable')}\n"
            f"Audience: {context.get('audience', '')}\n"
            f"Output language: {context['language']}"
        )
        return {
            "reply": "Aapki details tayyar hain. Review karein:\n" + summary +
                     "\n\nApprove karne par project create hoga. Abhi product file generate nahi hogi.",
            "next_step": "review",
            "context": context,
            "ready_for_review": True
        }

    if step == "review":
        if message.lower() in ("approve", "approved", "yes", "haan", "han"):
            return {
                "reply": "Approval mil gaya. App ab existing project workflow mein project create kar sakti hai.",
                "approved": True,
                "project_payload": {
                    "name": context.get("idea", "New digital product")[:120],
                    "market": context.get("market", "USA"),
                    "product_type": context.get("product_type", "printable"),
                    "audience": context.get("audience", ""),
                    "custom_instructions": context.get("custom_instructions", "")
                },
                "context": context
            }
        if message.lower() in ("cancel", "no", "nahin", "nahi"):
            return {
                "reply": "Theek hai. Project create nahi kiya gaya.",
                "approved": False,
                "cancelled": True,
                "context": {}
            }
        return {
            "reply": "Approve ya Cancel select karein.",
            "next_step": "review",
            "context": context,
            "ready_for_review": True
        }

    raise HTTPException(400, "Unknown chat step")


class AssistantChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=50000)
    history: list[dict] = Field(default_factory=list)


@router.post("/assistant-chat")
def assistant_chat(data: AssistantChatRequest):
    message = data.message.strip()
    if not message:
        raise HTTPException(400, "Message cannot be empty")

    history = []
    total_chars = 0
    for item in data.history[-16:]:
        role = str(item.get("role", ""))
        content = str(item.get("content", "")).strip()
        if role not in ("user", "assistant") or not content:
            continue
        content = content[:12000]
        if total_chars + len(content) > 35000:
            break
        history.append({"role": role, "content": content})
        total_chars += len(content)

    try:
        contents = []
        for item in history:
            contents.append({
                "role": "user" if item["role"] == "user" else "model",
                "parts": [{"text": item["content"]}],
            })
        contents.append({
            "role": "user",
            "parts": [{"text": message}],
        })

        response = gemini_client().models.generate_content(
            model=gemini_model(),
            contents=contents,
            config={
                "system_instruction": (
                    "You are Digital Empire's AI assistant inside Digital Product AI Studio. "
                    "Help with digital product research, ebooks, printables, planners, "
                    "workbooks, international markets, pricing hypotheses, and publishing. "
                    "Reply in the language used by the user. Be accurate, practical and clear. "
                    "Never claim live research, verified sales, or completed publishing unless "
                    "actually verified. Ask for approval before consequential project actions. "
                    "Do not expose secrets or API keys."
                ),
                "max_output_tokens": 3000,
                "temperature": 0.6,
            },
        )
        answer = (response.text or "").strip()
        if not answer:
            raise HTTPException(502, "Gemini returned an empty response")
        return {"reply": answer}
    except HTTPException:
        raise
    except Exception as exc:
        logger.exception(
            "Gemini chat failure (type=%s code=%s)",
            type(exc).__name__, getattr(exc, "code", None)
        )
        raise HTTPException(502, f"Gemini chat failed: {type(exc).__name__}")


# Universal Digital Product Creator — structured draft generation
class ProductCreateRequest(BaseModel):
    title: str = Field(min_length=2, max_length=180)
    product_type: str = Field(min_length=2, max_length=50)
    topic: str = Field(min_length=5, max_length=3000)
    audience: str = Field(default="General audience", max_length=300)
    language: str = Field(default="English", max_length=60)
    page_count: int = Field(default=10, ge=3, le=30)


class ProductApprovalRequest(BaseModel):
    approved: bool




PRODUCT_TYPES = {
    "ebook": "eBook",
    "activity_book": "Printable Activity Book",
    "coloring_book": "Coloring Book",
    "puzzle_book": "Puzzle and Game Book",
    "workbook": "Workbook",
    "planner": "Planner",
    "journal": "Journal",
    "flashcards": "Flashcards",
    "greeting_cards": "Greeting Cards",
    "business_templates": "Business Templates",
    "worksheets": "Educational Worksheets",
    "digital_bundle": "Digital Product Bundle",
}


@router.post("/product-create")
def create_digital_product(data: ProductCreateRequest):
    product_type = data.product_type.strip().lower()
    if product_type not in PRODUCT_TYPES:
        raise HTTPException(
            400,
            "Unsupported product type. Choose one of: "
            + ", ".join(PRODUCT_TYPES.keys())
        )

    product_name = PRODUCT_TYPES[product_type]

    prompt = f"""
Create an original, useful digital product draft.

PRODUCT TYPE: {product_name}
TITLE: {data.title}
TOPIC: {data.topic}
TARGET AUDIENCE: {data.audience}
LANGUAGE: {data.language}
REQUIRED PAGE/SECTION COUNT: {data.page_count}

Return valid JSON only, using this exact structure:
{{
  "title": "...",
  "subtitle": "...",
  "description": "...",
  "product_type": "{product_type}",
  "pages": [
    {{
      "heading": "...",
      "page_type": "...",
      "instructions": "...",
      "content": "...",
      "items": ["..."]
    }}
  ],
  "quality_notes": ["..."],
  "fact_check_notes": ["..."]
}}

Create exactly {data.page_count} pages/sections.
Make every page useful and specific to the selected product type.
Do not repeat generic filler across pages.
Use the requested language.
For activity, puzzle, worksheet and flashcard products, write clear
questions, tasks and answer information where appropriate.
For planners and journals, create practical prompts and usable sections.
For coloring books, describe a distinct illustration brief for each page;
do not claim that text descriptions are finished drawings.
For greeting cards, create distinct front and inside message concepts.
For business templates, include usable fields and clear placeholders.
For bundles, describe each distinct included asset.
Do not claim that a printable grid, illustration, chart or visual asset
has been rendered unless it is actually included in the returned data.
Clearly identify any content that requires human review.
"""

    result = ask_ai(prompt, 12000)

    if not isinstance(result, dict):
        raise HTTPException(502, "AI returned an invalid product draft")

    pages = result.get("pages")
    if not isinstance(pages, list) or len(pages) != data.page_count:
        raise HTTPException(
            502,
            f"AI must return exactly {data.page_count} pages/sections."
        )

    for index, page in enumerate(pages, 1):
        if not isinstance(page, dict):
            raise HTTPException(502, f"Page {index} has an invalid format")

        heading = page.get("heading")
        content = page.get("content")
        if not isinstance(heading, str) or not heading.strip():
            raise HTTPException(502, f"Page {index} has no heading")
        if not isinstance(content, str) or len(content.strip()) < 20:
            raise HTTPException(502, f"Page {index} has incomplete content")

        for field in ("instructions", "page_type"):
            if not isinstance(page.get(field), str):
                raise HTTPException(
                    502, f"Page {index} is missing {field}"
                )

        if not isinstance(page.get("items", []), list):
            raise HTTPException(502, f"Page {index} items must be a list")

    for field in ("title", "description", "subtitle"):
        if not isinstance(result.get(field), str) or not result[field].strip():
            raise HTTPException(502, f"Product draft is missing {field}")

    result["product_type"] = product_type
    result["market"] = "USA and UK"
    result["approval_status"] = "pending"
    result["approved_at"] = None
    result["audience"] = data.audience
    result["language"] = data.language
    result["approval_required"] = True
    result["generation_mode"] = "ai_structured_draft"
    result["pdf_ready"] = False
    result["review_notice"] = (
        "This is a structured AI draft. Review its content and visual assets "
        "before publishing. PDF layout and printable artwork are a separate step."
    )

    draft_id = uuid.uuid4().hex[:12]
    draft_path = EXPORTS / f"product_draft_{draft_id}.json"
    draft_path.write_text(
        json.dumps(result, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )

    return {
        "status": "success",
        "draft_id": draft_id,
        "title": result["title"],
        "product_type": product_type,
        "pages": len(pages),
        "content_file": draft_path.name,
        "pdf_ready": False,
        "approval_required": True,
        "draft": result,
        "message": "Structured draft generated. Review before PDF production."
    }


# Universal Creator: explicit approval, PDF export and secure download.

def _get_product_draft(draft_id: str):
    if not re.fullmatch(r"[a-f0-9]{12}", draft_id):
        raise HTTPException(404, "Product draft not found")

    path = EXPORTS / f"product_draft_{draft_id}.json"
    if not path.is_file():
        raise HTTPException(404, "Product draft not found")

    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        raise HTTPException(500, "Product draft could not be read")

    if not isinstance(data, dict):
        raise HTTPException(500, "Product draft has an invalid format")

    return path, data


@router.post("/product-create/{draft_id}/approval")
def approve_product_draft(draft_id: str, data: ProductApprovalRequest):
    path, draft = _get_product_draft(draft_id)

    if data.approved:
        draft["approval_status"] = "approved"
        draft["approved_at"] = datetime.now(timezone.utc).isoformat()
        message = "Draft approved. PDF export is now available."
    else:
        draft["approval_status"] = "rejected"
        draft["approved_at"] = None
        draft["pdf_ready"] = False
        draft["pdf_file"] = None

        old_pdf = EXPORTS / f"product_draft_{draft_id}_letter.pdf"
        old_a4 = EXPORTS / f"product_draft_{draft_id}_a4.pdf"
        for old_file in (old_pdf, old_a4):
            if old_file.exists():
                old_file.unlink()

        message = "Approval declined. PDF export is locked."

    path.write_text(
        json.dumps(draft, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )

    return {
        "draft_id": draft_id,
        "approval_status": draft["approval_status"],
        "approved_at": draft["approved_at"],
        "pdf_ready": draft.get("pdf_ready", False),
        "message": message
    }


@router.post("/product-create/{draft_id}/export/pdf")
def export_product_pdf(draft_id: str, size: str = "letter"):
    path, draft = _get_product_draft(draft_id)

    if draft.get("approval_status") != "approved":
        raise HTTPException(
            403,
            "Explicit approval is required before PDF export."
        )

    chosen_size = size.lower()
    if chosen_size not in ("letter", "a4"):
        raise HTTPException(400, "PDF size must be letter or a4")

    pages = draft.get("pages")
    if not isinstance(pages, list) or not pages:
        raise HTTPException(400, "Product draft has no pages")

    lines = [
        f"# {draft.get('title', 'Digital Product')}",
        "",
        str(draft.get("subtitle", "")),
        "",
        str(draft.get("description", "")),
        ""
    ]

    for index, page in enumerate(pages, 1):
        if not isinstance(page, dict):
            raise HTTPException(400, f"Invalid content on page {index}")

        lines.extend([
            f"## {page.get('heading', f'Section {index}')}",
            "",
            f"**Section type:** {page.get('page_type', 'Content')}",
            "",
            str(page.get("instructions", "")),
            "",
            str(page.get("content", "")),
            ""
        ])

        items = page.get("items", [])
        if isinstance(items, list):
            for item in items:
                lines.append(f"- {item}")
            lines.append("")

    lines.extend([
        "## Quality review",
        ""
    ])

    for note in draft.get("quality_notes", []):
        lines.append(f"- {note}")

    lines.extend(["", "## Fact-check notes", ""])

    for note in draft.get("fact_check_notes", []):
        lines.append(f"- {note}")

    output = EXPORTS / f"product_draft_{draft_id}_{chosen_size}.pdf"

    try:
        from .printable import build_ai_product_pdf

        page_count = build_ai_product_pdf(
            output,
            draft.get("title", "Digital Product"),
            draft.get("market", "USA and UK"),
            chosen_size,
            "\n".join(lines)
        )
    except Exception:
        logger.exception("Universal product PDF export failed")
        raise HTTPException(500, "PDF generation failed. Review the draft and try again.")

    draft["pdf_ready"] = True
    draft["pdf_file"] = output.name
    draft["pdf_size"] = chosen_size
    draft["pdf_pages"] = page_count
    draft["exported_at"] = datetime.now(timezone.utc).isoformat()

    path.write_text(
        json.dumps(draft, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )

    return {
        "status": "success",
        "draft_id": draft_id,
        "approval_status": draft["approval_status"],
        "pdf_ready": True,
        "size": chosen_size,
        "pages": page_count,
        "download_url": f"/studio/product-create/{draft_id}/download/pdf?size={chosen_size}",
        "message": "Approved digital product PDF generated."
    }


@router.get("/product-create/{draft_id}/download/pdf")
def download_product_pdf(draft_id: str, size: str = "letter"):
    _, draft = _get_product_draft(draft_id)

    if draft.get("approval_status") != "approved":
        raise HTTPException(403, "Approval is required before PDF download.")

    chosen_size = size.lower()
    if chosen_size not in ("letter", "a4"):
        raise HTTPException(400, "PDF size must be letter or a4")

    filename = f"product_draft_{draft_id}_{chosen_size}.pdf"
    output = EXPORTS / filename

    if not draft.get("pdf_ready") or draft.get("pdf_file") != filename:
        raise HTTPException(404, "Export the approved PDF first.")

    if not output.is_file():
        raise HTTPException(404, "PDF file not found. Export it again.")

    return FileResponse(
        str(output),
        media_type="application/pdf",
        filename=f"digital_product_{draft_id}_{chosen_size}.pdf"
    )
