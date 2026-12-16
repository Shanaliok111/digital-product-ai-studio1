from reportlab.lib.pagesizes import letter, A4
from reportlab.lib import colors
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.units import inch
from reportlab.platypus import (
    SimpleDocTemplate, Paragraph, Spacer, PageBreak,
    Table, TableStyle, KeepTogether
)
from xml.sax.saxutils import escape


PAGES = [
("Christmas Day Quest", ["A FAMILY ADVENTURE ACTIVITY BOOK", "Ages 5–12", "Name: __________________________", "A day of puzzles, kindness, imagination and family fun."], "Draw your favourite Christmas scene."),
("Welcome, Adventurer!", ["Welcome to your Christmas quest! Complete the activities with family or friends.", "You can write, draw, colour and solve clues. Ask an adult for help whenever needed.", "There is no race. Enjoy the adventure together."], "Draw yourself as a Christmas adventurer."),
("Guide for Parents and Caregivers", ["Recommended ages: 5–12. Younger children may need help reading.", "Prepare pencils, crayons and this printed activity book.", "An adult should hide clues in safe, visible places. Never hide clues near heat, appliances, medicines or outside without supervision.", "Adapt activities to your child's abilities."], "Notes for our family:"),
("Quest Supply Checklist", ["Check each item when ready:", "□ Printed activity pages", "□ Pencils and erasers", "□ Crayons or coloured pencils", "□ A safe place for the treasure hunt", "□ A small optional family surprise"], "What else will we need?"),
("The Christmas Morning Mystery", ["On Christmas morning, a mysterious envelope appears beside the tree.", "Inside is a message: “A special family treasure is waiting. Work together, solve the clues and discover what makes today wonderful.”", "Your adventure begins with one important rule: everyone helps."], "Draw the mysterious envelope."),
("The Missing Star", ["The family discovers that the paper star for the celebration is missing.", "A trail of clues leads through the home. Each clue reveals a value: kindness, teamwork, gratitude and joy.", "The final clue says: “The brightest star is the one you share.”"], "Design a special star."),
("Your Adventurer Badge", ["Choose your adventurer name.", "My name: __________________________", "My special skill: ____________________", "I help my team by: ___________________", "My team promise: We listen, share and stay safe."], "Design and colour your badge."),
("Family Quest Checklist", ["□ Read the adventure story together.", "□ Solve at least three riddles.", "□ Complete a family kindness challenge.", "□ Try a drawing activity.", "□ Finish a puzzle.", "□ Celebrate everyone's effort."], "Add your own family quest."),
("Treasure Hunt: How to Play", ["An adult hides the clue cards in safe, accessible places.", "Read one clue at a time. Walk, do not run. Stay with your group.", "If a clue is difficult, ask for a hint. The goal is teamwork, not speed."], "Draw a map of your safe treasure-hunt area."),
("Treasure Hunt Clue 1", ["I keep food and drinks cool. Find me where the milk stays cold.", "Answer: __________________________", "Adult note: Place the next clue somewhere safe and accessible nearby."], "Draw what you found."),
("Treasure Hunt Clue 2", ["I am soft and comfortable. You may sit on me to read a story.", "Answer: __________________________", "Remember to walk carefully around furniture."], "Draw the next clue location."),
("Treasure Hunt Clue 3", ["I let sunlight shine into a room. You can look outside through me.", "Answer: __________________________", "Look only from a safe place indoors."], "Draw what you can see outside."),
("Treasure Hunt Clue 4", ["I have pages and stories, but I am not a television. Find a place where books are kept.", "Answer: __________________________", "Ask an adult if you need help."], "Draw your favourite book."),
("Treasure Hunt Clue 5", ["I help you tell the time. My hands or numbers show when the day moves along.", "Answer: __________________________", "Do not climb to reach a clue."], "Draw a clock showing your favourite time."),
("Treasure Hunt Final Message", ["You solved the clues by thinking and working together!", "Your treasure can be a family hug, a shared story, a small treat or a special game.", "The real treasure is the fun you shared."], "Draw or write about your treasure."),
("Christmas Riddle Time", ["1. I sparkle on a tree but I am not a star in the sky. What am I?", "2. I am wrapped but I am not a sandwich. What am I?", "3. I can be sung by a group. What am I?", "4. I am cold and can fall from clouds in winter. What am I?"], "Write your answers here."),
("Word Scramble", ["Unscramble these Christmas words:", "1. R A T S  __________________", "2. E E R T  __________________", "3. F T I G  __________________", "4. W O S N  __________________", "5. L L B E  __________________"], "Create one more scrambled word."),
("Christmas Word Search", ["Find these words in the letter rows below. Words go left to right.", "STAR   TREE   GIFT   SNOW", "S T A R X G I F T", "T R E E Q W P L M", "S N O W A B C D E", "Circle each word with a pencil."], "Write another Christmas word."),
("Match the Words", ["Draw a line to match each word with its meaning:", "1. Gift — something given to someone", "2. Kindness — being caring and helpful", "3. Family — people who care for one another", "4. Celebrate — to enjoy a special occasion"], "Write one sentence using the word kindness."),
("Count the Decorations", ["Imagine a tree with 4 red stars, 3 gold bells and 5 paper snowflakes.", "How many decorations are there altogether? ______", "How many more snowflakes than bells? ______", "If you add 2 stars, how many stars now? ______"], "Draw and count your own decorations."),
("Pattern Puzzle", ["Complete each pattern:", "1. Star, bell, star, bell, ______, ______", "2. Red, green, red, green, ______, ______", "3. Tree, tree, gift, tree, tree, ______"], "Create a pattern of your own."),
("Spot the Difference", ["Draw two Christmas trees. Make five small changes in the second tree.", "Ask a family member to find all five differences.", "Possible changes: one extra ornament, a different star, a missing present, a changed branch or a new ribbon."], "Draw your two trees here."),
("Christmas Colouring: Winter Scene", ["Colour a peaceful winter scene. Add snow, a house, trees and a bright sky.", "Use any colours you like. Your picture does not have to look like anyone else's."], "COLOURING SPACE"),
("Christmas Colouring: Gift Boxes", ["Draw three gift boxes in different shapes and sizes.", "Decorate each with patterns, ribbons, dots or stars.", "Use your favourite colours."], "COLOURING SPACE"),
("Design a Christmas Sweater", ["Create a fun sweater design. Add shapes, stars, snowflakes, stripes or funny patterns.", "Give your sweater a name."], "SWEATER DESIGN SPACE"),
("Design a Holiday Ornament", ["Design a paper ornament that could hang safely on a tree.", "Add a pattern, a border and a short message of kindness."], "ORNAMENT DESIGN SPACE"),
("My Christmas Memory", ["Write or draw three happy memories:", "1. A favourite family moment:", "2. Something that made me laugh:", "3. Someone who helped me:"], "MY MEMORY PICTURE"),
("My Christmas Wish", ["One wish for my family:", "One wish for my community:", "One kind action I can take:"], "DRAW YOUR WISH"),
("Kindness Challenge Cards", ["Choose one or more challenges:", "□ Help tidy a shared space.", "□ Thank someone for their help.", "□ Share a game or toy.", "□ Make a cheerful card.", "□ Invite someone to join an activity."], "Write about the kindness challenge you chose."),
("Family Charades", ["Act out these ideas without speaking. Let others guess:", "1. Decorating a tree", "2. Building a snowperson", "3. Wrapping a gift", "4. Singing a song", "5. Finding a hidden present"], "Add two charades of your own."),
("Family Story Builder", ["Take turns adding one sentence to a story about a magical winter journey.", "Beginning: One morning, our family found a tiny golden key...", "Middle: The key opened a mysterious little box...", "Ending: Together, we discovered..."], "Write or draw your favourite part."),
("Holiday Would You Rather?", ["Would you rather build a snow fort or decorate a tree? Why?", "Would you rather give a handmade gift or write a kind letter? Why?", "Would you rather sing together or play a family game? Why?"], "Create your own question."),
("Design a Family Celebration", ["Plan a celebration that everyone can enjoy.", "Our activity: ______________________", "Things we need: ____________________", "Who will help: _____________________", "How we will include everyone: _______"], "Draw your celebration plan."),
("Gratitude Tree", ["Write or draw something you are thankful for on each branch.", "Think about people, experiences, places, helpful actions and little everyday joys."], "DRAW YOUR GRATITUDE TREE"),
("My Favourite Things", ["My favourite family activity:", "My favourite winter food:", "My favourite story:", "A person I appreciate:", "Something new I learned:"], "Draw your favourite thing."),
("Quest Review", ["I completed these activities:", "□ Treasure hunt", "□ Riddles and puzzles", "□ Colouring or drawing", "□ Family challenge", "□ Kindness activity", "My proudest moment was:"], "Draw your proudest moment."),
("Answer Key for Adults", ["Riddle suggestions: 1. Ornament or decoration; 2. A present; 3. A song; 4. Snow.", "Scramble: STAR, TREE, GIFT, SNOW, BELL.", "Counting: 12 decorations; 2 more snowflakes than bells; 6 stars after adding 2.", "Pattern answers: star, bell; red, green; tree."], "Notes or alternative answers:"),
("My Completion Certificate", ["This certificate is proudly presented to:", "____________________________________", "For completing the Christmas Day Quest with creativity, teamwork and kindness.", "Date: ______________________________", "Signed: ____________________________"], "Decorate your certificate."),
("The End — Keep the Kindness Going", ["Congratulations, adventurer!", "You solved puzzles, shared ideas and made memories.", "Remember: kindness, imagination and teamwork can make an ordinary day special.", "Thank you for completing the Christmas Day Quest!"], "Draw a final picture of your family adventure."),
("My Christmas Promise", ["One kind thing I will do for someone:", "One way I will help my family:", "One happy memory I want to keep:", "My promise: I will share kindness throughout the year."], "Write or draw your Christmas promise.")
]



def build_quest_pdf(path, title, market="USA", size="letter"):
    pagesize = A4 if str(size).lower() == "a4" else letter
    width, height = pagesize
    styles = getSampleStyleSheet()

    styles.add(ParagraphStyle(
        name="QuestTitle", parent=styles["Title"],
        fontName="Helvetica-Bold", fontSize=27, leading=34,
        alignment=TA_CENTER, textColor=colors.HexColor("#176B45"),
        spaceAfter=18
    ))
    styles.add(ParagraphStyle(
        name="QuestHeading", parent=styles["Heading1"],
        fontName="Helvetica-Bold", fontSize=17, leading=22,
        textColor=colors.HexColor("#176B45"), spaceAfter=13
    ))
    styles.add(ParagraphStyle(
        name="QuestBody", parent=styles["BodyText"],
        fontSize=10.5, leading=15, textColor=colors.HexColor("#35443B"),
        spaceAfter=5
    ))
    styles.add(ParagraphStyle(
        name="QuestSmall", parent=styles["BodyText"],
        fontSize=9, leading=13, textColor=colors.HexColor("#755B32")
    ))
    styles.add(ParagraphStyle(
        name="QuestCoverSub", parent=styles["Heading2"],
        fontSize=14, leading=19, alignment=TA_CENTER,
        textColor=colors.HexColor("#A52B32"), spaceAfter=16
    ))

    green = colors.HexColor("#176B45")
    red = colors.HexColor("#A52B32")
    gold = colors.HexColor("#D5A63C")
    cream = colors.HexColor("#FFF8E9")
    pale_green = colors.HexColor("#EFF7F0")
    pale_red = colors.HexColor("#FFF0EE")

    def decorate(canvas, doc):
        canvas.saveState()
        canvas.setFillColor(cream)
        canvas.rect(0, height - 13, width, 13, fill=1, stroke=0)
        canvas.setFillColor(green)
        canvas.rect(0, height - 18, width, 5, fill=1, stroke=0)

        # Small festive corner decorations
        canvas.setFillColor(red)
        canvas.circle(30, height - 38, 5, fill=1, stroke=0)
        canvas.circle(width - 30, height - 38, 5, fill=1, stroke=0)
        canvas.setFillColor(gold)
        canvas.circle(45, height - 38, 3, fill=1, stroke=0)
        canvas.circle(width - 45, height - 38, 3, fill=1, stroke=0)

        canvas.setStrokeColor(gold)
        canvas.setLineWidth(1)
        canvas.line(42, 43, width - 42, 43)

        canvas.setFont("Helvetica-Bold", 8)
        canvas.setFillColor(green)
        canvas.drawString(44, 29, "DIGITAL EMPIRE")
        canvas.setFont("Helvetica", 8)
        canvas.setFillColor(red)
        canvas.drawRightString(width - 44, 29, f"Page {doc.page} of 40")
        canvas.restoreState()

    def cover_decor(canvas, doc):
        canvas.saveState()

        # Premium emerald and gold double frame
        canvas.setStrokeColor(gold)
        canvas.setLineWidth(3)
        canvas.roundRect(23, 27, width - 46, height - 54, 18, fill=0, stroke=1)

        canvas.setStrokeColor(green)
        canvas.setLineWidth(1.5)
        canvas.roundRect(31, 35, width - 62, height - 70, 14, fill=0, stroke=1)

        # Elegant top and bottom gold bands
        canvas.setFillColor(green)
        canvas.roundRect(38, height - 48, width - 76, 5, 2, fill=1, stroke=0)
        canvas.roundRect(38, 43, width - 76, 5, 2, fill=1, stroke=0)

        # Gold corner ornaments
        canvas.setStrokeColor(gold)
        canvas.setLineWidth(2)
        for x, y, dx, dy in [
            (43, 57, 1, 1),
            (width - 43, 57, -1, 1),
            (43, height - 57, 1, -1),
            (width - 43, height - 57, -1, -1)
        ]:
            canvas.circle(x, y, 8, fill=0, stroke=1)
            canvas.line(x, y, x + 13 * dx, y + 13 * dy)

        # Existing page decoration and footer
        decorate(canvas, doc)

        # Gold Christmas medallion
        canvas.setFillColor(red)
        canvas.circle(width / 2, height - 105, 19, fill=1, stroke=0)
        canvas.setStrokeColor(gold)
        canvas.setLineWidth(2)
        canvas.circle(width / 2, height - 105, 23, fill=0, stroke=1)
        canvas.setFillColor(gold)
        canvas.circle(width / 2 - 30, height - 105, 7, fill=1, stroke=0)
        canvas.circle(width / 2 + 30, height - 105, 7, fill=1, stroke=0)

        canvas.restoreState()

    story = []

    if len(PAGES) != 40:
        raise ValueError(f"Expected 40 pages, found {len(PAGES)}")

    for index, (heading, lines, box_label) in enumerate(PAGES):
        if index == 0:
            story.append(Spacer(1, 1.15 * inch))
            story.append(Paragraph(escape(title), styles["QuestTitle"]))
            story.append(Paragraph(
                "A FAMILY ADVENTURE ACTIVITY BOOK",
                styles["QuestCoverSub"]
            ))
            story.append(Paragraph(
                "AGES 5–12  |  PRINTABLE FAMILY EDITION",
                ParagraphStyle(
                    "CoverAge", parent=styles["QuestBody"],
                    alignment=TA_CENTER, textColor=green,
                    fontName="Helvetica-Bold", spaceAfter=18
                )
            ))
            for line in lines:
                if line not in (
                    "A FAMILY ADVENTURE ACTIVITY BOOK",
                    "Ages 5–12"
                ):
                    story.append(Paragraph(
                        escape(line),
                        ParagraphStyle(
                            "CoverLine", parent=styles["QuestBody"],
                            alignment=TA_CENTER, fontSize=12,
                            leading=18, spaceAfter=10
                        )
                    ))
        else:
            heading_box = Table(
                [[Paragraph(escape(heading), styles["QuestHeading"])]],
                colWidths=[width - 100]
            )
            heading_box.setStyle(TableStyle([
                ("BACKGROUND", (0, 0), (-1, -1), pale_green),
                ("BOX", (0, 0), (-1, -1), 1, green),
                ("LINEBEFORE", (0, 0), (0, -1), 5, red),
                ("LEFTPADDING", (0, 0), (-1, -1), 12),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                ("TOPPADDING", (0, 0), (-1, -1), 10),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
            ]))
            story.append(heading_box)
            story.append(Spacer(1, 12))

            for line_number, line in enumerate(lines):
                panel = Table(
                    [[Paragraph(escape(line), styles["QuestBody"])]],
                    colWidths=[width - 100]
                )
                panel.setStyle(TableStyle([
                    ("BACKGROUND", (0, 0), (-1, -1),
                     pale_green if line_number % 2 == 0 else cream),
                    ("LINEBEFORE", (0, 0), (0, -1), 3,
                     green if line_number % 2 == 0 else gold),
                    ("LEFTPADDING", (0, 0), (-1, -1), 10),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                    ("TOPPADDING", (0, 0), (-1, -1), 7),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
                ]))
                story.append(panel)
                story.append(Spacer(1, 5))

        story.append(Spacer(1, 13))
        box_height = 2.0 * inch if any(
            word in box_label.upper()
            for word in (
                "DRAW", "COLOUR", "DESIGN", "SWEATER",
                "ORNAMENT", "TREE", "PICTURE", "SPACE"
            )
        ) else 1.25 * inch

        box = Table(
            [[Paragraph(escape(box_label), styles["QuestSmall"])]],
            colWidths=[width - 100],
            rowHeights=[box_height]
        )
        box.setStyle(TableStyle([
            ("BACKGROUND", (0, 0), (-1, -1), pale_red),
            ("BOX", (0, 0), (-1, -1), 1.4, gold),
            ("LINEBEFORE", (0, 0), (0, -1), 4, red),
            ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ("LEFTPADDING", (0, 0), (-1, -1), 12),
            ("RIGHTPADDING", (0, 0), (-1, -1), 12),
            ("TOPPADDING", (0, 0), (-1, -1), 10),
        ]))
        story.append(box)

        if index < len(PAGES) - 1:
            story.append(PageBreak())

    doc = SimpleDocTemplate(
        str(path), pagesize=pagesize,
        rightMargin=50, leftMargin=50,
        topMargin=65, bottomMargin=58,
        title=title, author="Digital Empire"
    )
    doc.build(
        story,
        onFirstPage=cover_decor,
        onLaterPages=decorate
    )
    return len(PAGES)


def build_ai_product_pdf(path, title, market, size, markdown_text):
    """Render the saved AI-generated Markdown draft in a premium PDF."""
    import re
    from pathlib import Path
    from xml.sax.saxutils import escape as xml_escape
    from reportlab.lib.pagesizes import A4, letter
    from reportlab.lib import colors
    from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
    from reportlab.lib.enums import TA_CENTER
    from reportlab.lib.units import inch
    from reportlab.platypus import (
        SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle,
        KeepTogether
    )

    pagesize = A4 if str(size).lower() == "a4" else letter
    width, height = pagesize
    green = colors.HexColor("#176B45")
    gold = colors.HexColor("#D5A63C")
    cream = colors.HexColor("#FFF8E9")
    pale = colors.HexColor("#EFF7F0")
    ink = colors.HexColor("#35443B")

    styles = getSampleStyleSheet()
    styles.add(ParagraphStyle(
        name="AIProductTitle", parent=styles["Title"],
        fontName="Helvetica-Bold", fontSize=25, leading=31,
        alignment=TA_CENTER, textColor=green, spaceAfter=16
    ))
    styles.add(ParagraphStyle(
        name="AIProductH1", parent=styles["Heading1"],
        fontName="Helvetica-Bold", fontSize=17, leading=22,
        textColor=green, spaceBefore=15, spaceAfter=9
    ))
    styles.add(ParagraphStyle(
        name="AIProductH2", parent=styles["Heading2"],
        fontName="Helvetica-Bold", fontSize=13, leading=18,
        textColor=green, spaceBefore=11, spaceAfter=6
    ))
    styles.add(ParagraphStyle(
        name="AIProductH3", parent=styles["Heading3"],
        fontName="Helvetica-Bold", fontSize=11, leading=15,
        textColor=colors.HexColor("#755B32"), spaceBefore=8, spaceAfter=4
    ))
    styles.add(ParagraphStyle(
        name="AIProductBody", parent=styles["BodyText"],
        fontName="Helvetica", fontSize=9.5, leading=14,
        textColor=ink, spaceAfter=7
    ))
    styles.add(ParagraphStyle(
        name="AIProductBullet", parent=styles["BodyText"],
        fontName="Helvetica", fontSize=9.5, leading=14,
        textColor=ink, leftIndent=17, firstLineIndent=-9, spaceAfter=4
    ))
    styles.add(ParagraphStyle(
        name="AIProductMeta", parent=styles["BodyText"],
        fontSize=9, leading=13, alignment=TA_CENTER,
        textColor=colors.HexColor("#755B32"), spaceAfter=6
    ))

    def inline_markup(text):
        safe = xml_escape(text)
        safe = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", safe)
        safe = re.sub(r"\*(.+?)\*", r"<i>\1</i>", safe)
        return safe

    def decorate(canvas, doc):
        canvas.saveState()
        canvas.setFillColor(cream)
        canvas.rect(0, height - 12, width, 12, fill=1, stroke=0)
        canvas.setFillColor(green)
        canvas.rect(0, height - 17, width, 5, fill=1, stroke=0)
        canvas.setStrokeColor(gold)
        canvas.setLineWidth(0.8)
        canvas.line(42, 43, width - 42, 43)
        canvas.setFont("Helvetica-Bold", 8)
        canvas.setFillColor(green)
        canvas.drawString(44, 29, "DIGITAL EMPIRE")
        canvas.setFont("Helvetica", 8)
        canvas.setFillColor(colors.HexColor("#755B32"))
        canvas.drawRightString(width - 44, 29, f"Page {doc.page}")
        canvas.restoreState()

    story = [
        Spacer(1, 0.55 * inch),
        Paragraph(xml_escape(str(title)), styles["AIProductTitle"]),
        Paragraph(
            f"MARKET: {xml_escape(str(market))}  |  AI-GENERATED PRODUCT",
            styles["AIProductMeta"]
        ),
        Spacer(1, 0.18 * inch),
    ]

    lines = str(markdown_text or "").replace("\r\n", "\n").replace("\r", "\n").split("\n")
    paragraph_lines = []
    bullet_lines = []

    def flush_paragraph():
        nonlocal paragraph_lines
        if paragraph_lines:
            text = " ".join(x.strip() for x in paragraph_lines)
            story.append(Paragraph(inline_markup(text), styles["AIProductBody"]))
            paragraph_lines = []

    def flush_bullets():
        nonlocal bullet_lines
        if bullet_lines:
            for item in bullet_lines:
                story.append(Paragraph(
                    "• " + inline_markup(item), styles["AIProductBullet"]
                ))
            bullet_lines = []

    for raw in lines:
        line = raw.strip()
        if not line:
            flush_paragraph()
            flush_bullets()
            continue

        heading = re.match(r"^(#{1,3})\s+(.+)$", line)
        bullet = re.match(r"^(?:[-*+]|\u2022)\s+(.+)$", line)
        numbered = re.match(r"^\d+[.)]\s+(.+)$", line)

        if heading:
            flush_paragraph()
            flush_bullets()
            level = len(heading.group(1))
            style = {
                1: styles["AIProductH1"],
                2: styles["AIProductH2"],
                3: styles["AIProductH3"]
            }[level]
            story.append(Paragraph(inline_markup(heading.group(2)), style))
        elif bullet or numbered:
            flush_paragraph()
            item = (bullet or numbered).group(1)
            bullet_lines.append(item if bullet else line)
        else:
            flush_bullets()
            paragraph_lines.append(line)

    flush_paragraph()
    flush_bullets()

    if not story:
        raise ValueError("AI draft is empty; PDF was not created.")

    output = Path(path)
    output.parent.mkdir(parents=True, exist_ok=True)
    doc = SimpleDocTemplate(
        str(output), pagesize=pagesize,
        rightMargin=48, leftMargin=48,
        topMargin=58, bottomMargin=58,
        title=str(title), author="Digital Empire"
    )
    doc.build(story, onFirstPage=decorate, onLaterPages=decorate)
    return doc.page
