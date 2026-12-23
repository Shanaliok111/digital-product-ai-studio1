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

def _build_ebook_pdf(book: dict, ebook_id: str, fallback_title: str):
    filename = f"ebook_{ebook_id}.pdf"
    pdf_path = EXPORTS / filename
    if pdf_path.is_symlink() or pdf_path.resolve().parent != EXPORTS.resolve():
        raise HTTPException(400, "Unsafe eBook PDF path")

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
        Paragraph(escape(str(book.get("title", fallback_title))), styles["BookTitle"]),
        Paragraph(escape(str(book.get("subtitle", ""))), styles["Heading2"]),
        Spacer(1, 0.4 * inch),
        Paragraph("DIGITAL EMPIRE", styles["Heading2"]),
        PageBreak(),
        Paragraph("Contents", styles["BookHeading"])
    ]

    for i, chapter in enumerate(book["chapters"], 1):
        heading = str(chapter.get("heading", f"Chapter {i}"))
        story.append(Paragraph(f"{i}. {escape(heading)}", styles["BookText"]))

    story.append(PageBreak())
    story.append(Paragraph("Introduction", styles["BookHeading"]))
    story.append(Paragraph(
        escape(str(book.get("introduction", ""))).replace("\\n", "<br/>"),
        styles["BookText"]
    ))

    for i, chapter in enumerate(book["chapters"], 1):
        story.append(PageBreak())
        story.append(Paragraph(
            f"Chapter {i}: {escape(str(chapter.get('heading', '')))}",
            styles["BookHeading"]
        ))
        for paragraph in str(chapter.get("content", "")).splitlines():
            if paragraph.strip():
                story.append(Paragraph(escape(paragraph), styles["BookText"]))

    story.append(PageBreak())
    story.append(Paragraph("Conclusion", styles["BookHeading"]))
    story.append(Paragraph(
        escape(str(book.get("conclusion", ""))).replace("\\n", "<br/>"),
        styles["BookText"]
    ))
    story.append(Spacer(1, 20))
    story.append(Paragraph("Key Takeaways", styles["BookHeading"]))
    for item in book.get("key_takeaways", []):
        story.append(Paragraph("• " + escape(str(item)), styles["BookText"]))

    doc = SimpleDocTemplate(
        str(pdf_path), pagesize=letter,
        rightMargin=55, leftMargin=55,
        topMargin=55, bottomMargin=55,
        title=str(book.get("title") or fallback_title),
        author="Digital Empire"
    )
    doc.build(story)
    return filename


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
Write every user-facing part—including title, headings, descriptions, chapters, examples, takeaways and disclaimers—in the requested language and writing script. Keep JSON keys in English exactly as required by the schema. Avoid filler, repetition and unsupported claims.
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
    json_path = EXPORTS / f"ebook_{ebook_id}.json"

    book["approval_status"] = "pending"
    book["approval_required"] = True
    book["created_at"] = datetime.now(timezone.utc).isoformat()
    book["requested_language"] = data.language
    book["requested_audience"] = data.audience
    book["pdf_file"] = None

    json_path.write_text(
        json.dumps(book, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )

    return {
        "status": "success",
        "ebook_id": ebook_id,
        "title": book.get("title", data.title),
        "chapters": len(book["chapters"]),
        "approval_status": "pending",
        "approval_required": True,
        "review_url": f"/studio/ebooks/{ebook_id}",
        "content": book,
        "generation_mode": generation_mode,
        "message": "eBook saved for your review. Approve it to generate the PDF."
    }


@router.get("/ebooks/{ebook_id}/download")
def download_ebook(ebook_id: str):
    if not re.fullmatch(r"[a-f0-9]{12}", ebook_id):
        raise HTTPException(400, "Invalid eBook ID")

    json_path = EXPORTS / f"ebook_{ebook_id}.json"
    if (json_path.is_symlink() or not json_path.is_file()
            or json_path.resolve().parent != EXPORTS.resolve()):
        raise HTTPException(404, "eBook record not found")

    try:
        record = json.loads(json_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        raise HTTPException(500, "eBook record could not be read")

    # Older eBooks without an approval field remain downloadable.
    approval = str(record.get("approval_status", "approved")).lower()
    if approval != "approved":
        raise HTTPException(403, "eBook must be approved before downloading")

    filename = f"ebook_{ebook_id}.pdf"
    path = EXPORTS / filename
    if (path.is_symlink() or not path.is_file()
            or path.resolve().parent != EXPORTS.resolve()
            or record.get("pdf_file", filename) != filename):
        raise HTTPException(404, "Approved eBook PDF not found")

    return FileResponse(
        path,
        media_type="application/pdf",
        filename=f"Digital_Empire_eBook_{ebook_id}.pdf"
    )



# Guided chat intake. This is rule-based; it does not claim to be AI.
class ChatGuideRequest(BaseModel):
    step: str = "start"
    message: str = Field(min_length=1, max_length=50000)
    context: dict = Field(default_factory=dict)



@router.get("/products")
def list_saved_products():
    """List existing eBooks and Universal Creator drafts without exposing content."""
    items = []

    for path in EXPORTS.glob("ebook_*.json"):
        match = re.fullmatch(r"ebook_([a-f0-9]{12})\.json", path.name)
        if not match or path.is_symlink() or path.resolve().parent != EXPORTS.resolve():
            continue
        ebook_id = match.group(1)
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            if not isinstance(data, dict):
                continue
            pdf = EXPORTS / f"ebook_{ebook_id}.pdf"
            approval = str(data.get("approval_status", "approved")).lower()
            pdf_ready = (
                approval == "approved"
                and pdf.is_file()
                and not pdf.is_symlink()
                and pdf.resolve().parent == EXPORTS.resolve()
                and data.get("pdf_file", pdf.name) == pdf.name
            )
            status = (
                "ready" if pdf_ready else
                approval if approval in ("pending", "rejected") else
                "approved"
            )
            items.append({
                "id": ebook_id,
                "title": str(data.get("title") or "Untitled eBook"),
                "type": "ebook",
                "status": status,
                "approval_status": approval,
                "chapters": len(data.get("chapters", [])) if isinstance(data.get("chapters"), list) else 0,
                "created_at": str(data.get("created_at") or datetime.fromtimestamp(path.stat().st_mtime, timezone.utc).isoformat()),
                "review_url": f"/studio/ebooks/{ebook_id}",
                "download_url": f"/studio/ebooks/{ebook_id}/download" if pdf_ready else None,
                "available_sizes": [],
                "download_urls": {},
            })
        except (OSError, json.JSONDecodeError, ValueError):
            continue

    for path in EXPORTS.glob("product_draft_*.json"):
        match = re.fullmatch(r"product_draft_([a-f0-9]{12})\.json", path.name)
        if not match or path.is_symlink() or path.resolve().parent != EXPORTS.resolve():
            continue
        draft_id = match.group(1)
        try:
            draft = json.loads(path.read_text(encoding="utf-8"))
            if not isinstance(draft, dict):
                continue
            approval = str(draft.get("approval_status", "pending")).lower()
            urls = {}
            sizes = []
            if approval == "approved" and draft.get("pdf_ready") is True:
                for size in ("letter", "a4"):
                    filename = f"product_draft_{draft_id}_{size}.pdf"
                    pdf = EXPORTS / filename
                    if draft.get("pdf_file") == filename and pdf.is_file():
                        sizes.append(size)
                        urls[size] = f"/studio/product-create/{draft_id}/download/pdf?size={size}"

            items.append({
                "id": draft_id,
                "title": str(draft.get("title") or "Untitled Product"),
                "type": str(draft.get("product_type") or "digital_product"),
                "status": "ready" if sizes else approval,
                "approval_status": approval,
                "pages": len(draft.get("pages", [])) if isinstance(draft.get("pages"), list) else 0,
                "created_at": datetime.fromtimestamp(path.stat().st_mtime, timezone.utc).isoformat(),
                "download_url": None,
                "available_sizes": sizes,
                "download_urls": urls,
            })
        except (OSError, json.JSONDecodeError, ValueError):
            continue

    items.sort(key=lambda item: item.get("created_at", ""), reverse=True)
    return {"items": items}


@router.post("/chat")
def guided_chat(data: ChatGuideRequest):
    step = data.step.strip().lower()
    message = data.message.strip()
    context = dict(data.context or {})

    lang = str(context.get("ui_language", "en")).lower().split("-")[0]
    if re.search(r"\b(kya|kaise|kis|chahte|bataein|batao|mujhe|hai|hain)\b", message.lower()):
        lang = "roman"
    translations = {
        "en": ["What digital product would you like to create?", "Which market: USA, UK or both?", "Choose product type: ebook, printable, planner, workbook or bundle.", "Who is the target audience?", "Which language should the product use?", "Your details are ready. Review:", "After approval, a project will be created. No product file yet.", "Approval received. The project can now be created.", "No project was created.", "Please select Approve or Cancel."],
        "roman": ["Aap kis digital product ka idea banana chahte hain?", "Aap kis market ko target karna chahte hain: USA, UK ya dono?", "Product ki type kya hogi: ebook, printable, planner, workbook ya bundle?", "Is product ko kaun khareedega? Apni audience batayein.", "Product kis zaban mein banana hai?", "Aapki details tayyar hain. Review karein:", "Approve karne par project create hoga. Abhi product file generate nahi hogi.", "Approval mil gaya. Project create kiya ja sakta hai.", "Theek hai. Project create nahi kiya gaya.", "Approve ya Cancel select karein."],
        "ur": ["آپ کون سی ڈیجیٹل پروڈکٹ بنانا چاہتے ہیں؟", "آپ کس مارکیٹ کو ہدف بنانا چاہتے ہیں: امریکہ، برطانیہ یا دونوں؟", "پروڈکٹ کی قسم منتخب کریں: ای بک، پرنٹ ایبل، پلانر، ورک بک یا بنڈل۔", "اس پروڈکٹ کے خریدار کون ہوں گے؟", "پروڈکٹ کس زبان میں بنانی ہے؟", "آپ کی تفصیلات تیار ہیں۔ جائزہ لیں:", "منظوری کے بعد پروجیکٹ بنے گا، ابھی فائل نہیں بنے گی۔", "منظوری مل گئی۔ پروجیکٹ بنایا جا سکتا ہے۔", "کوئی پروجیکٹ نہیں بنایا گیا۔", "Approve یا Cancel منتخب کریں۔"],
        "sd": ["توهان ڪهڙي ڊجيٽل پراڊڪٽ ٺاهڻ چاهيو ٿا؟", "ڪهڙي مارڪيٽ: USA، UK يا ٻئي؟", "پراڊڪٽ جو قسم چونڊيو: اي بڪ، پرنٽ ايبل، پلانر، ورڪ بڪ يا بنڊل.", "هن پراڊڪٽ جا خريدار ڪير هوندا؟", "پراڊڪٽ ڪهڙي ٻوليءَ ۾ ٺاهڻي آهي؟", "توهان جا تفصيل تيار آهن. جائزو وٺو:", "منظوري کان پوءِ پروجيڪٽ ٺهندو، فائل هاڻي نه ٺهندي.", "منظوري ملي وئي. پروجيڪٽ ٺاهي سگهجي ٿو.", "ڪو پروجيڪٽ نه ٺاهيو ويو.", "Approve يا Cancel چونڊيو."],
        "ar": ["ما المنتج الرقمي الذي تريد إنشاءه؟", "ما السوق المستهدف: الولايات المتحدة أم المملكة المتحدة أم كلاهما؟", "اختر نوع المنتج: كتاب إلكتروني أو ملف للطباعة أو مخطط أو كراسة عمل أو حزمة.", "من هم المشترون المستهدفون؟", "ما لغة المنتج المطلوبة؟", "التفاصيل جاهزة. يرجى المراجعة:", "بعد الموافقة سيتم إنشاء المشروع، ولن يُنشأ الملف الآن.", "تمت الموافقة. يمكن إنشاء المشروع الآن.", "لم يتم إنشاء أي مشروع.", "يرجى اختيار Approve أو Cancel."]
    }
    t = translations.get(lang, translations["en"])


    if step == "start":
        return {
            "reply": t[0],
            "next_step": "idea",
            "context": context,
            "ready_for_review": False
        }

    if step == "idea":
        context["idea"] = message
        return {
            "reply": t[1],
            "next_step": "market",
            "choices": ["USA", "UK", "Both"],
            "context": context,
            "ready_for_review": False
        }

    if step == "market":
        value = message.casefold()
        both_terms = ["both", "dono", "دونوں", "ٻئي", "كلاهما", "امریکہ اور برطانیہ", "usa and uk"]
        uk_terms = ["uk", "britain", "british", "برطانیہ", "انگلینڈ", "برطانيا", "المملكة المتحدة", "بريطانيا"]
        if any(term in value for term in both_terms) or ("usa" in value and "uk" in value):
            context["market"] = "Both"
        elif any(term in value for term in uk_terms):
            context["market"] = "UK"
        else:
            context["market"] = "USA"
        return {
            "reply": t[2],
            "next_step": "product_type",
            "choices": ["ebook", "printable", "planner", "workbook", "bundle"],
            "context": context,
            "ready_for_review": False
        }

    if step == "product_type":
        value = message.casefold()
        type_aliases = {
            "ebook": ["ebook", "e-book", "ای بک", "ای بُک", "ڪتاب", "كتاب", "کتاب"],
            "printable": ["printable", "print", "پرنٹ ایبل", "پرنٹ", "پرنٽ ايبل", "قابل للطباعة"],
            "planner": ["planner", "planning", "پلانر", "منصوبه", "مخطط"],
            "workbook": ["workbook", "worksheet", "ورک بک", "ورک بک", "ڪم جو ڪتاب", "كراسة عمل"],
            "bundle": ["bundle", "بندل", "بنڈل", "بنڊل", "حزمة", "مجموعة"],
        }
        selected = next(
            (kind for kind, terms in type_aliases.items()
             if any(term in value for term in terms)),
            None,
        )
        context["product_type"] = selected or "printable"
        return {
            "reply": t[3],
            "next_step": "audience",
            "context": context,
            "ready_for_review": False
        }

    if step == "audience":
        context["audience"] = message
        return {
            "reply": t[4],
            "next_step": "language",
            "context": context,
            "ready_for_review": False
        }

    if step == "language":
        context["language"] = message
        labels = {
            "en": ["Idea", "Market", "Product type", "Audience", "Output language"],
            "roman": ["Idea", "Market", "Product ki type", "Audience", "Product ki zaban"],
            "ur": ["آئیڈیا", "مارکیٹ", "پروڈکٹ کی قسم", "خریدار", "پروڈکٹ کی زبان"],
            "sd": ["خيال", "مارڪيٽ", "پراڊڪٽ جو قسم", "خريدار", "پراڊڪٽ جي ٻولي"],
            "ar": ["الفكرة", "السوق", "نوع المنتج", "الجمهور", "لغة المنتج"],
        }
        labels_for_lang = labels.get(lang, labels["en"])
        summary = (
            f"{labels_for_lang[0]}: {context.get('idea', '')}\n"
            f"{labels_for_lang[1]}: {context.get('market', 'USA')}\n"
            f"{labels_for_lang[2]}: {context.get('product_type', 'printable')}\n"
            f"{labels_for_lang[3]}: {context.get('audience', '')}\n"
            f"{labels_for_lang[4]}: {context['language']}"
        )
        return {
            "reply": t[5] + "\n" + summary + "\n\n" + t[6],
            "next_step": "review",
            "context": context,
            "ready_for_review": True
        }

    if step == "review":
        if message.casefold().strip() in (
            "approve", "approved", "yes", "haan", "han", "ji haan",
            "منظور", "ہاں", "جی ہاں", "ها", "هاں", "منظوري",
            "نعم", "موافق", "موافقة",
        ):
            return {
                "reply": t[7],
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
        if message.casefold().strip() in (
            "cancel", "no", "nahin", "nahi", "نہیں", "منسوخ",
            "نه", "منسوخي", "لا", "إلغاء", "الغاء",
        ):
            return {
                "reply": t[8],
                "approved": False,
                "cancelled": True,
                "context": {}
            }
        return {
            "reply": t[9],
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


@router.get("/ebooks/{ebook_id}")
def get_ebook_for_review(ebook_id: str):
    if not re.fullmatch(r"[a-f0-9]{12}", ebook_id):
        raise HTTPException(400, "Invalid eBook ID")

    path = EXPORTS / f"ebook_{ebook_id}.json"
    if path.is_symlink() or not path.is_file() or path.resolve().parent != EXPORTS.resolve():
        raise HTTPException(404, "eBook not found")

    try:
        book = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        raise HTTPException(500, "eBook record could not be read")

    if not isinstance(book, dict):
        raise HTTPException(500, "Invalid eBook record")

    book.setdefault("approval_status", "approved")
    return {"ebook_id": ebook_id, "book": book}


@router.post("/ebooks/{ebook_id}/approval")
def approve_ebook(ebook_id: str, data: ProductApprovalRequest):
    if not re.fullmatch(r"[a-f0-9]{12}", ebook_id):
        raise HTTPException(400, "Invalid eBook ID")

    json_path = EXPORTS / f"ebook_{ebook_id}.json"
    if (json_path.is_symlink() or not json_path.is_file()
            or json_path.resolve().parent != EXPORTS.resolve()):
        raise HTTPException(404, "eBook not found")

    try:
        book = json.loads(json_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        raise HTTPException(500, "eBook record could not be read")

    if not isinstance(book, dict) or not isinstance(book.get("chapters"), list):
        raise HTTPException(500, "Invalid eBook content")

    pdf_path = EXPORTS / f"ebook_{ebook_id}.pdf"

    if data.approved:
        try:
            filename = _build_ebook_pdf(
                book, ebook_id, str(book.get("title") or "eBook")
            )
        except Exception as exc:
            if pdf_path.exists() and not pdf_path.is_symlink():
                pdf_path.unlink()
            if isinstance(exc, HTTPException):
                raise
            logger.exception("eBook PDF generation failed")
            raise HTTPException(500, "PDF generation failed; eBook remains unapproved")

        book["approval_status"] = "approved"
        book["approved_at"] = datetime.now(timezone.utc).isoformat()
        book["pdf_file"] = filename
    else:
        book["approval_status"] = "rejected"
        book["approved_at"] = None
        book["pdf_file"] = None
        if pdf_path.is_symlink():
            raise HTTPException(400, "Unsafe eBook PDF path")
        if pdf_path.is_file():
            pdf_path.unlink()

    json_path.write_text(
        json.dumps(book, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )

    return {
        "ebook_id": ebook_id,
        "approval_status": book["approval_status"],
        "download_url": (
            f"/studio/ebooks/{ebook_id}/download" if data.approved else None
        ),
        "message": (
            "eBook approved. PDF is ready to download."
            if data.approved else "eBook rejected. No PDF is available."
        )
    }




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
Write every user-facing part—including title, subtitle, description, page headings, instructions, content and notes—in the requested language and writing script. Keep JSON keys and product_type identifiers unchanged in English. Do not switch languages unless the user asks.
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
