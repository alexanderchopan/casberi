#!/usr/bin/env python3
"""The website's docs say one thing, in today's words.

`website/docs.html` is the docs' index: a table of links for each part of the
app. `website/guide/*.html` are its pages, edited by hand. `website/llms-full.txt`
is all of it for a model, and the questions are repeated as structured data for
search engines. Copies kept by hand drifted for days before this existed, so
they are generated and checked here.

WHAT THIS CHECKS

  1. `llms-full.txt` is what the pages say, tables and all, in the index's order.
  2. Every page is in the index, every indexed page exists, and every page
     carries the index as its menu.
  3. Every page ends with links to the one before it and the one after, in the index's order.
  4. Every link between the site's own docs pages lands, its #anchor too.
  5. The questions' structured data is the questions.
  6. No retired word stands on the website (`RETIRED`, each with why), in any
     page or text file.

WHAT IT DOES NOT CHECK: that the docs are TRUE. Only a person reading the
rulings can say that. The version in "Describes Casberi x.y.z" is written by
`--write` from the project file and is never compared here, so a version bump
cannot fail a ship.

  website-docs-audit.py              check (exit 1 on drift)
  website-docs-audit.py --write      rebuild the menus, next and back, llms-full.txt, the structured data and the version
  website-docs-audit.py --self-test  prove the check catches what it claims to
"""
import html, json, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WEB = ROOT / "website"

# A word the app stopped saying, and where. Whole words; "Coinbase" is not "coin".
RETIRED = [
    (r"\bLibrary\b", "Library is named Apps"),
    (r"\bThreats\b", "Threats is Risks"),
    (r"\b[Cc]oins?\b", "say tokens, never coins"),
    (r"\b[Ss]liders?\b", "Move has no slider"),
    (r"\bLend\b", "Move's Lend is Earn"),
]


def plain(x):
    x = html.unescape(re.sub(r"<[^>]+>", "", x))
    for a, b in (("’", "'"), ("‘", "'"), ("“", '"'), ("”", '"')):
        x = x.replace(a, b)
    return re.sub(r"\s+", " ", x).strip()


def index_of(docs):
    """[(group, [(path, title)])], as docs.html lists them."""
    return [(plain(g), [(p, plain(t)) for p, t in re.findall(r"<th><a href=\"(guide/[^\"#]+)\">(.*?)</a></th>", t)])
            for g, t in re.findall(r"<h2>([^<]*)</h2>\s*<table class=\"index\">(.*?)</table>", docs, re.S)]


MENU = re.compile(r"(<!-- menu:[^>]*-->\n)(.*?)(<!-- /menu -->)", re.S)


def menu_for(docs, path):
    rows = []
    for group, pages in index_of(docs):
        links = "".join(f'<a{" class=" + chr(34) + "now" + chr(34) if p == path else ""} href="{p.split("/")[1]}">{html.escape(t).replace("&#x27;", "’")}</a>'
                        for p, t in pages)
        rows.append(f"<div><b>{group}</b>{links}</div>\n")
    return '<nav class="menu" aria-label="Docs">\n' + "".join(rows) + "</nav>\n"


NEXT = re.compile(r"(<!-- next:[^>]*-->\n)(.*?)(<!-- /next -->)", re.S)


def next_for(docs, path):
    """Back and Next, in the index's order. The first page goes back to the index."""
    order = [("docs.html", "All docs")] + [page for _, group in index_of(docs) for page in group]
    at = [p for p, _ in order].index(path) if path in dict(order) else None
    if at is None:
        return ""

    def link(cls, word, page):
        href = "../docs.html" if page[0] == "docs.html" else page[0].split("/")[1]
        return f'<a class="{cls}" href="{href}"><span>{word}</span>{html.escape(page[1]).replace("&#x27;", "’")}</a>'
    links = [link("back", "Back", order[at - 1])] + ([link("next", "Next", order[at + 1])] if at + 1 < len(order) else [])
    return '<nav class="turn" aria-label="Next and back">' + "".join(links) + "</nav>\n"


TOKEN = re.compile(
    r"<h1>(?P<h1>.*?)</h1>|<h2[^>]*>(?P<h2>.*?)</h2>|<h3[^>]*>(?P<h3>.*?)</h3>|<ol>(?P<ol>.*?)</ol>|<ul[^>]*>(?P<ul>.*?)</ul>"
    r"|<table(?P<table>.*?)</table>|<p(?P<cls>[^>]*)>(?P<p>.*?)</p>", re.S)


def text_of(page):
    """One page as Markdown. Its source links stay on the page."""
    out = []
    for m in TOKEN.finditer(page[page.index("<main"):page.index("</main>")]):
        g = m.groupdict()
        for tag, mark in (("h1", "## "), ("h2", "### "), ("h3", "#### ")):
            if g[tag] is not None:
                out.append(mark + plain(g[tag]) + "\n")
        for tag, mark in (("ol", "{}. "), ("ul", "- ")):
            if g[tag] is not None:
                out += [mark.format(i) + plain(li) for i, li in enumerate(re.findall(r"<li>(.*?)</li>", g[tag], re.S), 1)] + [""]
        if g["table"] is not None:
            rows = [[plain(c) for c in re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", tr, re.S)]
                    for tr in re.findall(r"<tr>(.*?)</tr>", g["table"], re.S)]
            if "<thead" not in g["table"]:
                rows.insert(0, [""] * len(rows[0]))
            rows.insert(1, ["---"] * len(rows[0]))
            out += ["| " + " | ".join(r) + " |" for r in rows] + [""]
        if g["p"] is not None and 'class="src"' not in g["cls"]:
            out.append(plain(g["p"]) + "\n")
    return "\n".join(out).strip()


def text_for(docs, pages):
    head = ("# Casberi docs\n\nWebsite: https://casberi.app · Docs: https://casberi.app/docs.html · "
            "App Store: https://apps.apple.com/us/app/casberi/id6788637831 · Privacy: https://casberi.app/privacy.html\n\n")
    order = [p for _, group in index_of(docs) for p, _ in group]
    return head + "\n\n\n".join([text_of(docs)] + [text_of(pages[p]) for p in order if p in pages]) + "\n"


LD = re.compile(r"(<script type=\"application/ld\+json\">)(.*?)(</script>)", re.S)


def ld_for(page):
    rows = [{"@type": "Question", "name": plain(q), "acceptedAnswer": {"@type": "Answer", "text": plain(a)}}
            for q, a in re.findall(r"<h2 class=\"q\">(.*?)</h2>\s*<p>(.*?)</p>", page, re.S)]
    return json.dumps({"@context": "https://schema.org", "@type": "FAQPage", "mainEntity": rows}, ensure_ascii=False)


def retired_in(name, text):
    hits = []
    for n, line in enumerate(text.split("\n"), 1):
        if len(line) > 6000:      # an inlined icon, never prose
            continue
        for pattern, why in RETIRED:
            hits += [f"{name}:{n}: \"{m.group(0)}\" — {why}" for m in re.finditer(pattern, line)]
    return hits


def written(docs, pages):
    """The pages with their menus and structured data as they should be."""
    out = {}
    for name, page in pages.items():
        page = MENU.sub(lambda m: m.group(1) + menu_for(docs, name) + m.group(3), page)
        page = NEXT.sub(lambda m: m.group(1) + next_for(docs, name) + m.group(3), page)
        out[name] = LD.sub(lambda m: m.group(1) + ld_for(page) + m.group(3), page)
    return out


def dead_links(site):
    """Links from a docs page to another page here that isn't there, or to a part of one that isn't."""
    out = []
    for name, page in site.items():
        for href in re.findall(r"<a [^>]*href=\"([^\"]+)\"", page):
            if re.match(r"[a-z]+:|/", href):
                continue
            path, _, part = href.partition("#")
            if not path:
                target = name
            elif path.startswith("../"):
                target = path[3:]
            else:
                target = "guide/" + path if name.startswith("guide/") else path
            if target not in site:
                out.append(f"{name} links {href}, which isn't there")
            elif part and f'id="{part}"' not in site[target]:
                out.append(f"{name} links {href}, and that page has no #{part}")
    return out


def problems(docs, pages, text, others=()):
    """Every way the copies disagree. `others` is (name, text) for the rest of the site."""
    out = []
    listed = [p for _, group in index_of(docs) for p, _ in group]
    out += [f"{p} is in the index and isn't there" for p in listed if p not in pages]
    out += [f"docs.html does not list {p}" for p in pages if p not in listed]
    should = written(docs, pages)
    out += [f"{p}'s menu, next and back, or structured data is out of date — run scripts/website-docs-audit.py --write"
            for p in pages if pages[p] != should[p] or not MENU.search(pages[p]) or not NEXT.search(pages[p])]
    if text != text_for(docs, pages):
        out.append("llms-full.txt is not what the docs say — run scripts/website-docs-audit.py --write")
    if not re.search(r"<p class=\"updated\">Last updated ", docs):
        out.append("docs.html has no \"Last updated\" line")
    out += dead_links({"docs.html": docs, **pages, **dict(others)})
    for name, body in (("docs.html", docs), ("llms-full.txt", text), *pages.items(), *others):
        out += retired_in(name, body)
    return out


def version():
    m = re.search(r"MARKETING_VERSION = ([0-9.]+);", (ROOT / "Casberi/Casberi.xcodeproj/project.pbxproj").read_text())
    return m.group(1) if m else None


def guide():
    return {f"guide/{p.name}": p.read_text(encoding="utf-8") for p in sorted((WEB / "guide").glob("*.html"))}


def site():
    return [(p.name, p.read_text(encoding="utf-8")) for p in sorted(WEB.glob("*.html")) + sorted(WEB.glob("*.txt"))
            if p.name not in ("docs.html", "llms-full.txt")]


def self_test():
    docs = ('<main><h1>Docs</h1><h2>Move money</h2>\n<table class="index"><tr><th><a href="guide/send.html">Send</a></th><td>Pay someone.</td></tr></table>'
            '<h2>Help</h2>\n<table class="index"><tr><th><a href="guide/questions.html">Questions</a></th><td>Answers.</td></tr></table>'
            '<p class="updated">Last updated May 1, 2026 · Describes Casberi 9.9.9.</p></main>')
    slot = "<!-- menu: made -->\n<!-- /menu -->"
    turn = "<!-- next: made -->\n<!-- /next -->"
    pages = written(docs, {
        "guide/send.html": '<main><h1>Send</h1><ol><li>Press <b>Send</b>.</li></ol><h2 id="fees">Fees</h2><table class="wide"><thead><tr><th>From</th><th>Fee</th></tr></thead>'
                           '<tbody><tr><th>Public</th><td>Network fee</td></tr></tbody></table><p class="src">Source: x</p>' + turn + '</main>' + slot,
        "guide/questions.html": '<main><h1>Questions</h1><h2 class="q">Is it free?</h2>\n<p>It’s free. <a href="send.html#fees">Fees</a></p>' + turn + '</main>' + slot
                                + '<script type="application/ld+json"></script>'})
    text = text_for(docs, pages)
    ok = True

    def expect(label, cond):
        nonlocal ok
        print(("  ok   " if cond else "  FAIL ") + label)
        ok = ok and cond

    def caught(word, d=docs, p=pages, t=text, others=()):
        return any(word in x for x in problems(d, p, t, others))

    def edit(name, a, b):
        assert a in pages[name]
        return {**pages, name: pages[name].replace(a, b)}

    expect("pages and the copies made from them agree", problems(docs, pages, text) == [])
    for want in ("## Send", "1. Press Send.", "| From | Fee |\n| --- | --- |\n| Public | Network fee |", "It's free. Fees"):
        expect(f"the text says: {want!r}", want in text)
    expect("a source line stays out of the text", "Source: x" not in text)
    expect("the menu marks the page you're on", 'class="now" href="send.html"' in pages["guide/send.html"])
    expect("a page links the next one", 'class="next" href="questions.html"' in pages["guide/send.html"])
    expect("the first page goes back to the index", 'class="back" href="../docs.html"' in pages["guide/send.html"])
    expect("the last page has no next", 'class="next"' not in pages["guide/questions.html"])
    expect("next and back stay out of the text", "All docs" not in text)
    # mutations: each must be caught
    expect("a fee changed on a page only is caught", caught("llms-full.txt is not", p=edit("guide/send.html", "Network fee", "Nothing")))
    expect("a sentence changed in the text only is caught", caught("llms-full.txt is not", t=text.replace("Press Send", "Tap Send")))
    expect("an answer changed without its structured data is caught", caught("structured data is out", p=edit("guide/questions.html", "<p>It’s free.", "<p>It costs $1.")))
    expect("a stale menu is caught", caught("menu, next", p=edit("guide/send.html", ">Questions</a>", ">Help</a>")))
    expect("a next link to the wrong page is caught", caught("next and back", p=edit("guide/send.html", 'class="next" href="questions.html"', 'class="next" href="send.html"')))
    expect("a page with no next and back is caught", caught("next and back", p={**pages, "guide/send.html": NEXT.sub("", pages["guide/send.html"])}))
    expect("a page with no menu is caught", caught("menu, next", p={**pages, "guide/send.html": MENU.sub("", pages["guide/send.html"])}))
    expect("a page the index leaves out is caught", caught("does not list guide/new.html", p={**pages, "guide/new.html": pages["guide/send.html"]}))
    expect("an indexed page that isn't there is caught", caught("is in the index and isn't", p={k: v for k, v in pages.items() if "send" not in k}))
    expect("a link to a missing page is caught", caught("which isn't there", p=edit("guide/questions.html", "send.html#fees", "sent.html")))
    expect("a link to a missing part is caught", caught("has no #cost", p=edit("guide/questions.html", "send.html#fees", "send.html#cost")))
    expect("a home page link to a missing part is caught", caught("index.html links", others=[("index.html", '<a href="guide/send.html#gone">x</a>')]))
    expect("a missing date line is caught", caught("no \"Last updated\"", d=docs.replace('class="updated"', 'class="was"')))
    for word in ("Library", "Threats", "coin", "Coins", "slider"):
        expect(f"the retired word \"{word}\" is caught on another page", caught(f'index.html:1: "{word}"', others=[("index.html", f"<p>Open the {word} now.</p>")]))
    expect("a retired word on a docs page is caught", caught("guide/send.html:", p=edit("guide/send.html", "Network fee", "coins")))
    for fine in ("Coinbase", "library of Alexandria in lowercase", "threats in lowercase", "Risks", "Apps"):
        expect(f"\"{fine}\" passes", retired_in("x", f"<p>{fine}</p>") == [])
    expect("an inlined icon's long line is not read as prose", retired_in("x", "Library " + "A" * 7000) == [])
    print("website-docs-audit self-test:", "passed" if ok else "FAILED")
    return 0 if ok else 1


def main():
    if "--self-test" in sys.argv:
        return self_test()
    docs, pages, full = (WEB / "docs.html").read_text(encoding="utf-8"), guide(), WEB / "llms-full.txt"
    if "--write" in sys.argv:
        v = version()
        if v:
            docs = re.sub(r"(Describes Casberi )[0-9.]+[0-9]", rf"\g<1>{v}", docs)
            (WEB / "docs.html").write_text(docs, encoding="utf-8")
        for name, page in written(docs, pages).items():
            if page != pages[name]:
                (WEB / name).write_text(page, encoding="utf-8")
        pages = guide()
        full.write_text(text_for(docs, pages), encoding="utf-8")
    found = problems(docs, pages, full.read_text(encoding="utf-8"), others=site())
    for p in found:
        print("✗", p)
    if found:
        return 1
    print(f"✓ website docs: {len(pages)} pages, their menus, links, structured data and llms-full.txt agree; no retired word on {len(site()) + len(pages) + 2} files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
