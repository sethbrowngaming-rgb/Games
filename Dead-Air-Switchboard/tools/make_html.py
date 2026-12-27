"""itch.io's description box takes HTML, not Markdown: python tools/make_html.py  ->  copy/itch-description.html"""
import html, os, re
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); out = []; mode = None
def inline(x):
    x = html.escape(x, quote=False); x = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", x); x = re.sub(r"\*(.+?)\*", r"<em>\1</em>", x)
    return re.sub(r"(https?://[^\s<]+)", r'<a href="\1">\1</a>', x)
def to(m):
    global mode
    if mode and mode != m: out.append("</%s>" % mode)
    if m and mode != m: out.append("<%s>" % m)
    mode = m
for l in open(os.path.join(R, "copy", "itch-description.md"), encoding="utf-8").read().splitlines()[1:]:   # the page already shows the title
    l = l.strip()
    if l.startswith("|"):
        c = [inline(x.strip()) for x in l.strip("|").split("|")]
        if set("".join(c)) <= {"-"}: continue
        tag = "td" if mode == "table" else "th"; to("table"); out.append("<tr>" + "".join("<%s>%s</%s>" % (tag, x, tag) for x in c) + "</tr>")
    elif l.startswith("- "): to("ul"); out.append("<li>%s</li>" % inline(l[2:]))
    elif re.match(r"\d+\. ", l): to("ol"); out.append("<li>%s</li>" % inline(l.split(". ", 1)[1]))
    elif l.startswith("## "): to(None); out.append("<h2>%s</h2>" % inline(l[3:]))
    elif l: to(None); out.append("<p>%s</p>" % inline(l))
to(None); open(os.path.join(R, "copy", "itch-description.html"), "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n"); print(len(out), "lines")
