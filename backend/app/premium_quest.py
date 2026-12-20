from pathlib import Path
from html import escape
import random

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_LEFT
from reportlab.lib.pagesizes import letter, A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.units import inch
from reportlab.platypus import (
    SimpleDocTemplate, Paragraph, Spacer, PageBreak, Table, TableStyle,
    KeepTogether, HRFlowable
)

GREEN = colors.HexColor("#0B3B2C")
GOLD = colors.HexColor("#C6A34A")
PALE = colors.HexColor("#F3F7F2")
INK = colors.HexColor("#26352F")
MUTED = colors.HexColor("#65736B")
WHITE = colors.white

PAGES = [
("Christmas Day Quest", [
    "A premium family adventure for curious minds.",
    "40 pages of puzzles, treasure hunts, creative missions and STEM challenges.",
    "Ages 6–10 | Family edition | Digital Empire",
    "Name: __________________________________",
    "My team: _________________________________",
]),
("Welcome, Christmas Explorer!", [
    "Today is not an ordinary day. A special Christmas message has been hidden, and your family has been invited to solve the mystery.",
    "Complete the missions, collect the clues and discover the final secret.",
    "You do not need to finish everything at once. Take breaks, work together and enjoy the adventure.",
    "Your explorer rule: be curious, be kind and never give up after the first try.",
]),
("Guide for Parents and Helpers", [
    "Preparation: provide pencils, colouring materials, scrap paper, a ruler and a few safe household items for the STEM missions.",
    "Treasure hunt safety: place clues at reachable, safe locations. Never hide clues near electrical sockets, heaters, sharp objects, medicines, stairs or outside without adult supervision.",
    "Read instructions aloud for younger children. Let older children explain their reasoning rather than simply giving answers.",
    "Creative activities have no single correct answer. The answer key covers puzzles with definite solutions.",
]),
("Your Mission Briefing", [
    "A mysterious note has arrived: 'The Christmas message is safe, but the final code is locked. Find the clues hidden in today's missions.'",
    "Your mission has four stages: observe, solve, create and share.",
    "Write one word you associate with Christmas: __________________________",
    "Choose your explorer strength: curiosity / teamwork / creativity / patience.",
    "Mission progress: Stage 1 ____  Stage 2 ____  Stage 3 ____  Final code ____",
]),
("Treasure Hunt: Clue One", [
    "I keep food fresh, day and night. Open my door and look inside.",
    "Where should the next clue be placed? __________________________________",
    "Explorer tip: ask what object in your home matches the riddle. An adult should place the next clue in a safe, reachable spot.",
]),
("Treasure Hunt: Clue Two", [
    "I have many pages but I am not a tree. Open me and a new world you may see.",
    "Your answer: __________________________",
    "When you solve it, ask your helper for the next clue.",
]),
("Treasure Hunt: Clue Three", [
    "I help you see when the room is dark. I shine without being a star.",
    "Your answer: __________________________",
    "Do not touch switches or electrical items unless an adult says it is safe.",
]),
("Treasure Hunt: Clue Four", [
    "I have four legs but cannot walk. You may sit beside me to eat or talk.",
    "Your answer: __________________________",
    "Look for the next clue with your eyes. No climbing or moving heavy furniture.",
]),
("Treasure Hunt: Final Clue", [
    "You have used your eyes, your brain and teamwork too. Find your helper to discover what comes next for you.",
    "Tell your helper the four answers in order. Ask for the final message when all are correct.",
    "My four answers: 1. __________  2. __________  3. __________  4. __________",
]),
("Secret Number Code", [
    "Use A=1, B=2, C=3 and continue through the alphabet.",
    "Decode this message: 20 - 18 - 5 - 5",
    "Now decode: 7 - 9 - 6 - 20",
    "Write the two words: __________________ / __________________",
    "Create your own secret word using numbers: __________________________",
]),
("Christmas Riddle Challenge", [
    "1. I fall from the sky but I am not rain. What am I? __________________",
    "2. I ring but I am not a phone. What am I? __________________",
    "3. I can be wrapped but I am not a sandwich. What am I? ______________",
    "4. I shine on top of a tree. What am I? __________________",
    "Bonus: write a riddle of your own and ask someone to solve it.",
]),
("Word Scramble Workshop", [
    "Unscramble each Christmas word. Use every letter once.",
    "1. EERT  __________________",
    "2. WONS  __________________",
    "3. FGTI  __________________",
    "4. LLEB  __________________",
    "5. RATS  __________________",
    "Challenge: use any three answers in one sentence.",
]),
("The Christmas Word Search", [
    "Find the eight hidden words. Words run left to right in this puzzle.",
    "Words: STAR, TREE, BELL, GIFT, SNOW, JOY, PEACE, LIGHT.",
    "Circle each word. When you find one, cross it off the list.",
]),
("Christmas Maths Mission", [
    "1. There are 4 gift bags with 3 gifts in each. How many gifts? ______",
    "2. You decorate 18 cookies and share them equally among 3 people. How many each? ______",
    "3. A string has 25 lights. 7 are switched off. How many are still on? ______",
    "4. You have 12 red decorations and 9 gold decorations. How many altogether? ______",
    "Show your working: __________________________________________________",
]),
("The Logic Workshop", [
    "Three friends — Ali, Mia and Sam — each chose one decoration: a star, a bell or a snowflake.",
    "Ali did not choose the star. Mia chose the bell. Sam did not choose the snowflake.",
    "Which decoration did each friend choose?",
    "Ali: __________  Mia: __________  Sam: __________",
    "Explain the clue that helped you most: __________________________________",
]),
("Pattern Detective", [
    "Complete each pattern.",
    "1. STAR, BELL, STAR, BELL, ________, ________",
    "2. 2, 4, 6, 8, ________, ________",
    "3. RED, RED, GOLD, RED, RED, GOLD, ________",
    "4. 1, 3, 5, 7, ________, ________",
    "Create a pattern for a friend to solve: _________________________________",
]),
("Spot the Difference", [
    "Compare the two decoration rows. Find both differences.",
    "ROW A:  STAR | BELL | TREE | GIFT | SNOW",
    "ROW B:  STAR | BALL | TREE | GIFT | SUN",
    "Write the changed positions and words: ________________________________",
    "Now create a five-item row of your own and change two items for a friend.",
]),
("Christmas Maze Challenge", [
    "Find a route from START to FINISH. Move only through open cells; X marks a wall.",
    "S = START; F = FINISH. Blank cells are open paths. Do not move diagonally.",
    "Find the correct route and watch out for at least three dead ends.",
    "Check your completed route in the answer key after solving.",
]),
("STEM Mission: Build a Paper Bridge", [
    "Question: can one sheet of paper support a small toy?",
    "Materials: one sheet of paper, two books and a small lightweight object.",
    "Step 1: place the books a short distance apart. Lay flat paper across them and test gently.",
    "Step 2: fold the paper into an accordion shape. Test again with adult supervision.",
    "Record: flat paper held ______ units. Folded paper held ______ units.",
    "What changed? _______________________________________________________",
]),
("STEM Mission: Keep It Warm", [
    "Design a safe cover that may help a cup of warm water cool more slowly.",
    "Materials: two cups, room-temperature water, cloth or paper and an adult helper.",
    "An adult prepares the cups. Cover one cup and leave the other uncovered. Compare after 10 minutes without tasting the water.",
    "Prediction: _________________________________________________________",
    "Observation: ________________________________________________________",
    "What would you change in your design? _________________________________",
]),
("STEM Mission: Christmas Tower", [
    "Challenge: build the tallest free-standing tower using 10 sheets of scrap paper.",
    "Rules: no tape, no glue and no climbing. Build on a flat surface.",
    "My design sketch: ___________________________________________________",
    "Tower height: __________ cm",
    "What made it stable? _________________________________________________",
    "What would you improve in version two? ________________________________",
]),
("Choose-Your-Path Story: The Missing Star", [
    "The family tree is ready, but its special star has disappeared. You notice tiny silver marks near the window.",
    "Choose your path:",
    "A. Follow the marks carefully. Go to page 23.",
    "B. Ask everyone what they remember. Go to page 24.",
    "Before choosing, write one reason for your decision: ___________________",
]),
("Story Path A: Follow the Marks", [
    "You follow the silver marks and discover a small box beside a bookshelf. It is closed with a simple number lock.",
    "A note says: 'Add the number of bells (3) to the number of stars (4).' What number do you get? ______",
    "If your answer is 7, imagine the box opening. Inside is a note: 'Look where family stories live.'",
    "What do you think is hidden there? ____________________________________",
]),
("Story Path B: Ask the Family", [
    "You ask everyone calmly. A younger cousin remembers moving the star while tidying the decorations.",
    "Together, you check the safe decoration box and find the star wrapped in soft paper.",
    "What question helped the family most? _________________________________",
    "How did teamwork change the mystery? __________________________________",
]),
("The Final Story Ending", [
    "The star is returned to the tree. Everyone gathers around, and the missing message is revealed: 'The brightest part of a celebration is the kindness we share.'",
    "Write a different ending in which the star is found another way.",
    "My ending: __________________________________________________________",
    "_____________________________________________________________________",
]),
("Kindness Mission Cards", [
    "Choose two kind actions you can safely do today.",
    "□ Help tidy a shared space.   □ Make someone a cheerful card.",
    "□ Thank someone for their help.   □ Share a game or activity.",
    "□ Listen carefully when someone speaks.   □ Help set the table with permission.",
    "My two actions: ____________________ and ____________________",
    "How did the other person respond? _____________________________________",
]),
("Family Charades", [
    "Act out a Christmas or winter word without speaking. Others guess.",
    "Suggested words: snowman, present, candle, reindeer, bell, tree, wrapping, star.",
    "Player 1: __________________  Guess: __________________",
    "Player 2: __________________  Guess: __________________",
    "Create one new word for the next round: _______________________________",
]),
("Creative Studio: Design a Decoration", [
    "Invent a decoration that could be made from reusable household materials.",
    "Name: __________________________  Materials: _________________________",
    "Draw your design in the space below.",
    "_____________________________________________________________________",
    "_____________________________________________________________________",
    "How will you make it safe and sturdy? _________________________________",
]),
("Christmas Memory Map", [
    "Draw or write three moments you would like to remember.",
    "Moment one: _________________________________________________________",
    "Moment two: _________________________________________________________",
    "Moment three: _______________________________________________________",
    "A person I enjoyed spending time with: _________________________________",
]),
("Invent a New Holiday Game", [
    "Create a game that at least two people can play.",
    "Game name: ________________________  Players: _______________________",
    "What do you need? ___________________________________________________",
    "How do you play? ____________________________________________________",
    "How does someone win or finish? ______________________________________",
    "Test it once and improve one rule.",
]),
("Gratitude Tree", [
    "Write one thing you appreciate on each branch.",
    "I am thankful for: __________________  __________________",
    "I am thankful for: __________________  __________________",
    "Someone who helped me: ______________________________________________",
    "One way I can help someone: __________________________________________",
]),
("My Christmas Wish List", [
    "A wish for myself: __________________________________________________",
    "A wish for my family or friends: ______________________________________",
    "A wish for my community: _____________________________________________",
    "One wish I can help make happen through my own actions: ________________",
]),
("Christmas Around the World", [
    "Celebrations and winter traditions differ around the world.",
    "Choose a country or community to learn about with an adult.",
    "Place: __________________  A tradition: ______________________________",
    "A food, song or decoration connected with it: __________________________",
    "What is one respectful question you would like to ask? _________________",
]),
("Explorer Reflection", [
    "The puzzle I enjoyed most was: ________________________________________",
    "The hardest challenge was: ___________________________________________",
    "Something new I learned: ____________________________________________",
    "A person who helped me: _____________________________________________",
    "One skill I want to practise: _________________________________________",
]),
("The Final Christmas Quiz", [
    "1. How many sides does a triangle have? ______",
    "2. What is 5 + 7? ______",
    "3. Which is heavier: 1 kg of paper or 1 kg of stones? ______",
    "4. What comes next: 5, 10, 15, ______?",
    "5. Name one safe material that can be folded to make a paper bridge: ______",
    "6. What makes a good team? __________________________________________",
]),
("Unlock the Final Message", [
    "Use the first letter of each answer.",
    "1. A present for someone: __________",
    "2. Frozen water: __________",
    "3. An evergreen tree with needles: __________",
    "4. A tree's highest point: __________",
    "Write the first letters here: ____  ____  ____  ____",
    "Now write your own final message about kindness: ______________________",
]),
("Complete Answer Key: Puzzles", [
    "Treasure hunt: refrigerator, book, lamp, table.",
    "Number code: 20-18-5-5 = TREE; 7-9-6-20 = GIFT.",
    "Riddles: snow; bell; gift/present; star.",
    "Word scramble: TREE, SNOW, GIFT, BELL, STAR.",
    "Word search: STAR, TREE, BELL, GIFT, SNOW, JOY, PEACE, LIGHT.",
    "Maths: 12; 6; 18; 21.",
    "Logic: Mia = bell; Ali = snowflake; Sam = star.",
    "Patterns: STAR, BELL; 10, 12; RED, RED; 9, 11.",
]),
("Complete Answer Key: More Solutions", [
    "Spot the difference: position 2 changes from BELL to BALL; position 5 changes from SNOW to SUN. This activity contains two printed changes.",
    "Maze solution: RIGHT 4, DOWN 2, RIGHT 2, DOWN 6, RIGHT 2. The maze contains three dead ends.",
    "Final message puzzle: GIFT (GIFT, ICE, FIR, TOP).",
    "Paper bridge: results depend on the paper folds and test object; compare each trial fairly.",
    "Warm cup test: results depend on materials and room conditions; there is no single fixed measurement.",
    "Christmas tower: open-ended engineering challenge; stability and height depend on the design.",
    "Story path A number lock: 3 + 4 = 7.",
    "Final quiz: 3; 12; they weigh the same; 20; paper; answers about cooperation and listening vary.",
    "Creative, reflection and kindness activities have no single correct answer.",
]),
("Official Explorer Certificate", [
    "This certificate is proudly awarded to",
    "________________________________________________________",
    "for completing the Christmas Day Quest with curiosity, creativity and teamwork.",
    "Date: ____________________",
    "Helper's signature: ______________________________",
    "DIGITAL EMPIRE | FAMILY ADVENTURE EDITION",
]),
("The Christmas Promise", [
    "I will try to be kind, curious and helpful.",
    "I will listen to others, care for shared spaces and keep learning from mistakes.",
    "My personal promise: __________________________________________________",
    "_____________________________________________________________________",
    "Signed: ______________________________  Date: _______________________",
    "Thank you for taking part in Christmas Day Quest!",
]),
]

def make_word_grid():
    random.seed(2026)
    n = 10
    grid = [[random.choice("ABCDEFGHIJKLMNOPQRSTUVWXYZ") for _ in range(n)] for _ in range(n)]
    words = ["STAR", "TREE", "BELL", "GIFT", "SNOW", "JOY", "PEACE", "LIGHT"]
    placements = [(0,0),(1,1),(2,2),(3,3),(4,0),(5,1),(6,2),(7,0)]

    for word, (r, c) in zip(words, placements):
        for j, ch in enumerate(word):
            grid[r][c+j] = ch

    return grid


def make_styles():
    base = getSampleStyleSheet()
    return {
        "title": ParagraphStyle("QuestTitle", parent=base["Title"], fontName="Helvetica-Bold",
            fontSize=21, leading=25, textColor=GREEN, alignment=TA_CENTER, spaceAfter=15),
        "body": ParagraphStyle("QuestBody", parent=base["BodyText"], fontName="Helvetica",
            fontSize=9.2, leading=13, textColor=INK, spaceAfter=9),
        "small": ParagraphStyle("QuestSmall", parent=base["BodyText"], fontName="Helvetica",
            fontSize=8, leading=10, textColor=MUTED, alignment=TA_CENTER),
        "cover": ParagraphStyle("QuestCover", parent=base["Title"], fontName="Helvetica-Bold",
            fontSize=30, leading=35, textColor=GREEN, alignment=TA_CENTER, spaceAfter=18),
        "center": ParagraphStyle("QuestCenter", parent=base["BodyText"], fontName="Helvetica",
            fontSize=12, leading=17, textColor=INK, alignment=TA_CENTER, spaceAfter=12),
    }

def page_decor(canvas, doc, market):
    canvas.saveState()
    w, h = doc.pagesize
    canvas.setStrokeColor(GOLD)
    canvas.setLineWidth(1.1)
    canvas.rect(25, 25, w-50, h-50, stroke=1, fill=0)
    canvas.setStrokeColor(colors.HexColor("#DCE7DE"))
    canvas.setLineWidth(0.45)
    canvas.line(42, h-47, w-42, h-47)
    canvas.setFont("Helvetica-Bold", 8)
    canvas.setFillColor(GREEN)
    canvas.drawString(43, h-39, "DIGITAL EMPIRE")
    canvas.setFont("Helvetica", 7)
    canvas.setFillColor(MUTED)
    canvas.drawRightString(w-43, h-39, "CHRISTMAS DAY QUEST")
    canvas.line(42, 42, w-42, 42)
    canvas.drawString(43, 30, market.upper() + " EDITION")
    canvas.drawRightString(w-43, 30, f"PAGE {doc.page} OF 40")
    canvas.restoreState()

def grid_table(rows, widths, font=8):
    t = Table(rows, colWidths=widths, rowHeights=22)
    t.setStyle(TableStyle([
        ("GRID", (0,0), (-1,-1), 0.6, GOLD),
        ("BACKGROUND", (0,0), (-1,-1), PALE),
        ("TEXTCOLOR", (0,0), (-1,-1), GREEN),
        ("FONTNAME", (0,0), (-1,-1), "Helvetica-Bold"),
        ("FONTSIZE", (0,0), (-1,-1), font),
        ("ALIGN", (0,0), (-1,-1), "CENTER"),
        ("VALIGN", (0,0), (-1,-1), "MIDDLE"),
        ("LEFTPADDING", (0,0), (-1,-1), 3),
        ("RIGHTPADDING", (0,0), (-1,-1), 3),
    ]))
    return t

def build_premium_quest_pdf(path, market="USA", size="letter"):
    pagesize = A4 if size.lower() == "a4" else letter
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    styles = make_styles()
    story = []
    for index, (heading, lines) in enumerate(PAGES, start=1):
        if index == 1:
            story += [Spacer(1, 95), Paragraph("✦  DIGITAL EMPIRE  ✦", styles["small"]),
                      Spacer(1, 24), Paragraph(escape(heading), styles["cover"]),
                      HRFlowable(width="65%", thickness=2, color=GOLD, hAlign="CENTER"),
                      Spacer(1, 25)]
            for line in lines:
                story.append(Paragraph(escape(line), styles["center"]))
        else:
            story += [Spacer(1, 22), Paragraph(escape(heading), styles["title"]),
                      HRFlowable(width="100%", thickness=1, color=GOLD),
                      Spacer(1, 15)]
            for line in lines:
                story.append(Paragraph(escape(line), styles["body"]))
            if index == 13:
                g = make_word_grid()
                story += [Spacer(1, 8), grid_table(g, [31]*10, 9), Spacer(1, 8)]
            if index == 17:
                rows = [
                    ["ROW A", "STAR", "BELL", "TREE", "GIFT", "SNOW"],
                    ["ROW B", "STAR", "BALL", "TREE", "GIFT", "SUN"],
                ]
                story += [Spacer(1, 10), grid_table(rows, [48,65,65,65,65,65], 8)]
            if index == 18:
                maze = [
                    ["S", " ", " ", " ", " ", "X", " ", " ", " "],
                    ["X", "X", "X", "X", " ", "X", "X", "X", " "],
                    [" ", " ", " ", "X", " ", " ", " ", "X", " "],
                    [" ", "X", "X", "X", "X", "X", " ", "X", " "],
                    [" ", " ", " ", " ", " ", "X", " ", "X", " "],
                    ["X", "X", " ", "X", " ", "X", " ", "X", " "],
                    [" ", " ", " ", "X", " ", "X", " ", "X", " "],
                    [" ", "X", "X", "X", "X", "X", " ", "X", " "],
                    [" ", " ", " ", " ", " ", " ", " ", " ", "F"],
                ]
                maze_table = Table(maze, colWidths=[35]*9, rowHeights=[20]*9)
                maze_table.hAlign = "CENTER"
                maze_style = [
                    ("GRID", (0,0), (-1,-1), 0.65, GOLD),
                    ("BACKGROUND", (0,0), (-1,-1), PALE),
                    ("TEXTCOLOR", (0,0), (-1,-1), GREEN),
                    ("FONTNAME", (0,0), (-1,-1), "Helvetica-Bold"),
                    ("FONTSIZE", (0,0), (-1,-1), 8),
                    ("ALIGN", (0,0), (-1,-1), "CENTER"),
                    ("VALIGN", (0,0), (-1,-1), "MIDDLE"),
                    ("LEFTPADDING", (0,0), (-1,-1), 2),
                    ("RIGHTPADDING", (0,0), (-1,-1), 2),
                ]
                for r, row in enumerate(maze):
                    for c, cell in enumerate(row):
                        if cell == "X":
                            maze_style.append(("BACKGROUND", (c,r), (c,r), GREEN))
                            maze_style.append(("TEXTCOLOR", (c,r), (c,r), colors.white))
                        elif cell in ("S", "F"):
                            maze_style.append(("BACKGROUND", (c,r), (c,r), GOLD))
                            maze_style.append(("TEXTCOLOR", (c,r), (c,r), GREEN))
                maze_table.setStyle(TableStyle(maze_style))
                story += [Spacer(1, 8), maze_table, Spacer(1, 8)]
            if index in (19,20,21,28,29,30,31,32,33,34,35,36,40):
                story += [Spacer(1, 12), HRFlowable(width="100%", thickness=0.5, color=GOLD),
                          Spacer(1, 8), Paragraph("MY NOTES / DRAWING SPACE", styles["small"])]
                for _ in range(3):
                    story.append(Spacer(1, 25))
                    story.append(HRFlowable(width="100%", thickness=0.35, color=colors.HexColor("#D5DED7")))
        if index < 40:
            story.append(PageBreak())

    doc = SimpleDocTemplate(
        str(path), pagesize=pagesize,
        rightMargin=0.62*inch, leftMargin=0.62*inch,
        topMargin=0.78*inch, bottomMargin=0.72*inch,
        title="Christmas Day Quest - Digital Empire",
        author="Digital Empire",
        subject=f"Premium family activity book - {market}"
    )
    doc.build(story,
        onFirstPage=lambda c,d: page_decor(c,d,market),
        onLaterPages=lambda c,d: page_decor(c,d,market))
    return str(path)
