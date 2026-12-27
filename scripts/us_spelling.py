#!/usr/bin/env python3
"""US spelling for everything a person reads in the app.

Usage: us_spelling.py --fix | --check. Covers the text in Swift string literals and the App Store drafts.
build_data.py uses convert_data() for the data files, so new deliveries cannot bring British spelling back.
Identifiers, keys, quoted official text and source titles are never changed.
"""
import pathlib, re, sys
WORDS = {"licence": "license", "favourite": "favorite", "recognise": "recognize", "recognising": "recognizing", "colour": "color",
         "kilometre": "kilometer", "centimetre": "centimeter", "metre": "meter", "neighbour": "neighbor", "organise": "organize", "centre": "center",
         "grey": "gray", "behaviour": "behavior", "labelled": "labeled", "cancelled": "canceled", "catalogue": "catalog", "authorise": "authorize",
         "harbour": "harbor", "towards": "toward", "minimise": "minimize", "analyse": "analyze"}
WORD = re.compile(r"\b(" + "|".join(sorted(WORDS, key=len, reverse=True)) + r")(s|d|ed|ing|less|ing)?\b", re.I)
def convert(text):
    def one(m):
        new = WORDS[m[1].lower()]
        return (new[0].upper() + new[1:] if m[1][0].isupper() else new) + (m[2] or "")
    return WORD.sub(one, text)

PROSE = {"idClues", "distinguishing", "question", "summary", "notes", "note", "description", "rights", "gaps", "taxonNote", "handlingNotes", "habitat", "range", "caption", "reason"}
def convert_data(value, key=None):
    if isinstance(value, dict): return {k: convert_data(v, k) for k, v in value.items()}
    if isinstance(value, list): return [convert_data(v, key) for v in value]
    return convert(value) if isinstance(value, str) and key in PROSE else value

def convert_swift(source):
    """Changes only the words inside string literals that contain a space or start with a capital, never code in \\( )."""
    out, i, n = [], 0, len(source)
    def string(i):
        parts, j, start = [], i + 1, i + 1
        while source[j] != '"':
            if source[j] == "\\" and source[j + 1] == "(":
                parts.append(("text", source[start:j])); depth, k = 1, j + 2; code = ["\\("]; c = k
                while depth:
                    if source[k] == '"': code.append(source[c:k]); s, k = string(k); code.append(s); c = k; continue
                    depth += {"(": 1, ")": -1}.get(source[k], 0); k += 1
                code.append(source[c:k]); parts.append(("code", "".join(code))); j = start = k; continue
            j += 2 if source[j] == "\\" else 1
        parts.append(("text", source[start:j]))
        text = "".join(t for kind, t in parts if kind == "text")
        prose = " " in text.strip() or text[:1].isupper()
        return '"' + "".join(convert(t) if kind == "text" and prose else t for kind, t in parts) + '"', j + 1
    while i < n:
        if source.startswith("//", i): e = source.find("\n", i); e = n if e < 0 else e; out.append(source[i:e]); i = e
        elif source.startswith('"""', i) or source.startswith('#"', i):
            end = '"""' if source[i] == '"' else '"#'; e = source.index(end, i + 3) + len(end); out.append(source[i:e]); i = e
        elif source[i] == '"': s, i = string(i); out.append(s)
        else: out.append(source[i]); i += 1
    return "".join(out)

if __name__ == "__main__":
    root = pathlib.Path(__file__).resolve().parent.parent
    swift = [p for d in ("FinScout", "FinScoutUITests", "Packages/FinScoutKit/Sources") for p in (root / d).rglob("*.swift")]
    changed = []
    for p, f in [(p, convert_swift) for p in swift] + [(p, convert) for p in (root / "docs/app-store").glob("*.md")]:
        old = p.read_text(); new = f(old)
        if new != old:
            changed.append(str(p.relative_to(root)))
            if "--fix" in sys.argv: p.write_text(new)
    print("\n".join(changed) or "US spelling throughout")
    sys.exit(1 if changed and "--check" in sys.argv else 0)
