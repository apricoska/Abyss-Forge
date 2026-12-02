# Which attributes the game reads for each XML element, with their types, from Barotrauma's C# source.
# Complements tools/source_reads.py (which checks [Serialize] properties): here are the attributes the code reads
# by hand, so elements like <StatusEffect>, <SpawnItem>, <Containable>, <SlotIcon>, <Sound> get their full list.
#
# How it reads the code (per class body, nested classes apart):
#   - element.GetAttributeFloat("range", ...)          -> an attribute of the class's own element (type Float)
#   - switch (attribute.Name...) { case "type": ... }   -> attributes of the own element
#   - switch (subElement.Name...) { case "sound": ... subElement.GetAttributeString("file") ... new X(subElement) }
#                                                        -> attributes of the child element, plus everything class X reads
#
# Usage: python tools/element_reads.py <source root> serialize.json element_reads.json
import sys, os, re, json

src_root, serialize_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
serialize = json.load(open(serialize_path, encoding="utf-8-sig"))
enums = {name: [v["name"] for v in values] for name, values in serialize["enums"].items()}
by_short = {}
for t in serialize["types"]:
    by_short.setdefault(t["type"].split(".")[-1], t)
types_full = {t["type"]: t for t in serialize["types"]}

# Only code that reads item content
DIRS = ("Items", "StatusEffects", "Sounds", "Map/RoundSound", "Characters/AI/AITarget", "Map/MapEntity", "Characters/Attack", "Characters/Health", "Map/Explosion", "Particles", "Sprite",
        "Map/Lights", "Physics", "Map/PriceInfo", "Serialization", "GameSession/Data", "Utils")

def mask(text):
    """Same length text with comments and string contents blanked, so braces and parens can be matched."""
    out = list(text)
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if text.startswith("//", i):
            j = text.find("\n", i); j = n if j < 0 else j
            for k in range(i, j): out[k] = " "
            i = j
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2); j = n if j < 0 else j + 2
            for k in range(i, j): out[k] = " " if text[k] != "\n" else "\n"
            i = j
        elif c == '"' or (c == "@" and i + 1 < n and text[i + 1] == '"') or (c == "$" and i + 1 < n and text[i + 1] == '"'):
            start = i + (2 if c in "@$" else 1)
            j = start
            while j < n and text[j] != '"':
                j += 2 if text[j] == "\\" and c != "@" else 1
            for k in range(start, min(j, n)): out[k] = "x"
            i = j + 1
        elif c == "'":
            j = i + 1
            while j < n and text[j] != "'":
                j += 2 if text[j] == "\\" else 1
            for k in range(i + 1, min(j, n)): out[k] = "x"
            i = j + 1
        else:
            i += 1
    return "".join(out)

def match_close(masked, open_pos, o="{", c="}"):
    depth = 0
    for i in range(open_pos, len(masked)):
        if masked[i] == o: depth += 1
        elif masked[i] == c:
            depth -= 1
            if depth == 0: return i
    return len(masked) - 1

CLASS = re.compile(r"\b(?:class|struct)\s+(\w+)[^{;]*\{")
classes = {}   # name -> [(text, masked)] (own body without nested classes; partial classes add more)

for root, _, names in os.walk(src_root):
    rel = root.replace("\\", "/")
    for n in names:
        if not n.endswith(".cs"): continue
        path = (rel + "/" + n)
        if not any("/" + d in path for d in DIRS): continue
        text = open(os.path.join(root, n), encoding="utf-8", errors="ignore").read()
        masked = mask(text)
        spans = []
        for m in CLASS.finditer(masked):
            open_pos = m.end() - 1
            spans.append((m.group(1), open_pos, match_close(masked, open_pos)))
        for name, a, b in spans:
            inner = [(x, y) for nm, x, y in spans if x > a and y < b]
            # cut out nested classes
            keep_t, keep_m, pos = [], [], a
            for x, y in sorted(inner):
                if x < pos: continue
                keep_t.append(text[pos:x]); keep_m.append(masked[pos:x]); pos = y + 1
            keep_t.append(text[pos:b + 1]); keep_m.append(masked[pos:b + 1])
            classes.setdefault(name, []).append(("".join(keep_t), "".join(keep_m)))

CALL = re.compile(r"\b(\w+)\s*\.\s*GetAttribute(\w*)\s*\(")
# Static form: XMLExtensions.GetAttributeIdentifierArray(element, "primary", ...) — receiver, then the name
STATIC_CALL = re.compile(r"XMLExtensions\s*\.\s*GetAttribute(\w*)\s*\(\s*(\w+)\s*,\s*(\"[A-Za-z_][A-Za-z0-9_]*\"|nameof\([\w.]+\))")
OWN = {"element", "SourceElement", "sourceElement", "configElement", "Element", "ConfigElement"}
CHILD = {"subElement", "childElement", "subelement", "child", "e", "el"}
TYPE = {"Float": "float", "Int": "int", "Bool": "bool", "Vector2": "vector2", "Color": "color", "String": "string",
        "Identifier": "string", "Enum": "enum", "StringArray": "string", "IdentifierArray": "string", "Point": "vector2",
        "Vector4": "string", "Rect": "string", "UInt": "int", "Double": "float", "IntArray": "string", "FloatArray": "string",
        "IdentifierImmutableHashSet": "string", "Range": "string", "Vector3": "string", "Version": "string", "Character": "string"}
NAMEOF = re.compile(r"nameof\((?:[\w]+\.)*(\w+)\)")
LIT = re.compile(r'"([A-Za-z_][A-Za-z0-9_]*)"')

def read_call(text, masked, m):
    open_pos = m.end() - 1
    close = match_close(masked, open_pos, "(", ")")
    args = text[open_pos + 1:close]
    margs = masked[open_pos + 1:close]
    # Top-level arguments: GetAttributeX("name", default) or GetAttributeX(default, "name1", "name2")
    parts, depth, start = [], 0, 0
    for i, ch in enumerate(margs):
        if ch in "([{": depth += 1
        elif ch in ")]}": depth -= 1
        elif ch == "," and depth == 0: parts.append(args[start:i].strip()); start = i + 1
    parts.append(args[start:].strip())
    def name_of(arg):
        m1 = re.fullmatch(r'"([A-Za-z_][A-Za-z0-9_]*)"', arg)
        if m1: return m1.group(1).lower()
        m2 = re.fullmatch(r"nameof\((?:[\w]+\.)*(\w+)\)", arg)
        return m2.group(1).lower() if m2 else None
    first = name_of(parts[0]) if parts else None
    if first: names = [first]
    else: names = [n for n in (name_of(x) for x in parts[1:]) if n]
    suffix = m.group(2)
    kind = TYPE.get(suffix, "string" if suffix else "")
    enum_name = None
    if suffix == "Enum":
        em = re.search(r"\b([A-Z]\w+)\.\w+", args)
        if em and em.group(1) in enums: enum_name = em.group(1)
    return names, kind, enum_name

def add(dst, name, kind, enum_name=None):
    cur = dst.get(name)
    if cur is None or (cur.get("type", "") == "" and kind):
        dst[name] = {"type": kind}
        if enum_name: dst[name]["enum"] = enum_name

def case_groups(text, masked, block_open, block_close):
    """case "x": groups at the top level of a switch block -> [(names, start, end)]"""
    labels = []
    depth = 0
    i = block_open + 1
    while i < block_close:
        ch = masked[i]
        if ch == "{": depth += 1
        elif ch == "}": depth -= 1
        elif depth == 0 and masked.startswith("case ", i):
            m = re.match(r'case\s+"([^"]*)"\s*:', text[i:i + 120])
            if m: labels.append((m.group(1).lower(), i, i + m.end()))
            else: labels.append((None, i, i + 5))
        elif depth == 0 and masked.startswith("default", i) and re.match(r"default\s*:", masked[i:i + 12]):
            labels.append((None, i, i + 8))
        i += 1
    groups, current = [], []
    for k, (name, s, e) in enumerate(labels):
        nxt = labels[k + 1][1] if k + 1 < len(labels) else block_close
        if name is not None: current.append(name)
        between = masked[e:nxt].strip()
        if between and current:
            groups.append((current, e, nxt)); current = []
        elif between:
            current = []
    return groups

own = {}        # class -> {attr: {type}}
loose = {}      # class -> attributes read from other elements outside a switch (<Price> inside <Price>: childElement...)
children = {}   # class -> {child: {"attrs": {}, "helpers": set()}}
own_helpers = {}
for cname, parts in classes.items():
    o = own.setdefault(cname, {}); ch = children.setdefault(cname, {}); oh = own_helpers.setdefault(cname, set())
    for text, masked in parts:
        child_spans = []
        for sm in re.finditer(r"switch\s*\(\s*(\w+)\s*\.\s*(?:Name|NameAsIdentifier)", masked):
            var = sm.group(1)
            bo = masked.find("{", sm.end()); bc = match_close(masked, bo)
            groups = case_groups(text, masked, bo, bc)
            if var.lower().startswith("attr"):
                for names, s, e in groups:
                    for nm in names: add(o, nm, "")
                continue
            child_spans.append((bo, bc))
            for names, s, e in groups:
                region_t, region_m = text[s:e], masked[s:e]
                for cm in CALL.finditer(region_m):
                    if cm.group(1) in OWN: continue
                    nms, kind, en = read_call(region_t, region_m, cm)
                    for nm in names:
                        d = ch.setdefault(nm, {"attrs": {}, "helpers": set()})
                        for a in nms: add(d["attrs"], a, kind, en)
                for hm in re.finditer(r"new\s+(\w+)\s*\(\s*(?:\w+\s*,\s*)?(subElement|childElement|subelement)\b", region_m):
                    for nm in names: ch.setdefault(nm, {"attrs": {}, "helpers": set()})["helpers"].add(hm.group(1))
                for hm in re.finditer(r"(\w+)\.(?:FromXElement|Load|Create)\s*\(\s*(subElement|childElement)\b", region_m):
                    for nm in names: ch.setdefault(nm, {"attrs": {}, "helpers": set()})["helpers"].add(hm.group(1))
        lo = loose.setdefault(cname, {})
        for cm in STATIC_CALL.finditer(text):
            if any(bo <= cm.start() <= bc for bo, bc in child_spans): continue
            arg = cm.group(3)
            nm = arg.strip('"').lower() if arg.startswith('"') else arg[arg.rfind(".") + 1 if "." in arg else 7:-1].lower()
            add(o if cm.group(2) in OWN else lo, nm, TYPE.get(cm.group(1), "string" if cm.group(1) else ""))
        for cm in CALL.finditer(masked):
            if any(bo <= cm.start() <= bc for bo, bc in child_spans): continue
            nms, kind, en = read_call(text, masked, cm)
            for a in nms: add(o if cm.group(1) in OWN else lo, a, kind, en)
        for hm in re.finditer(r"new\s+(\w+)\s*\(\s*(?:\w+\s*,\s*)?element\b", masked):
            oh.add(hm.group(1))

def serialize_props(cname):
    out = {}
    t = by_short.get(cname)
    seen = set()
    while t and t["type"] not in seen:
        seen.add(t["type"])
        for p in t["properties"]: out.setdefault(p["name"].lower(), {"type": "serialize"})
        b = t.get("baseType")
        t = types_full.get(b) or by_short.get((b or "").split(".")[-1])
    return out

def chain_names(cname):
    out, t, seen = [], by_short.get(cname), set()
    while t and t["type"] not in seen:
        seen.add(t["type"]); out.append(t["type"].split(".")[-1])
        b = t.get("baseType"); t = types_full.get(b) or by_short.get((b or "").split(".")[-1])
    return out or [cname]

def class_reads(cname, depth=2, seen=None):
    """Everything a class reads from the element it is built from (own reads, [Serialize], helpers)."""
    seen = seen if seen is not None else set()
    out = {}
    for c in chain_names(cname):
        if c in seen: continue
        seen.add(c)
        for a, info in own.get(c, {}).items(): add(out, a, info["type"], info.get("enum"))
        for a, info in serialize_props(c).items(): out.setdefault(a, info)
        if depth > 0:
            for h in own_helpers.get(c, ()):
                for a, info in class_reads(h, depth - 1, seen).items(): out.setdefault(a, info)
    return out

# Child elements: everything any parent's case-block reads for that name (and the classes it builds)
child_reads = {}
for cname, ch in children.items():
    for child, d in ch.items():
        dst = child_reads.setdefault(child, {})
        for a, info in d["attrs"].items(): add(dst, a, info["type"], info.get("enum"))
        for h in d["helpers"]:
            for a, info in class_reads(h).items(): add(dst, a, info["type"], info.get("enum"))

# Per parent class too: an item's <Sprite> and a worn <Sprite> are read by different code
child_by_parent = {}
for cname, ch in children.items():
    for child, d in ch.items():
        dst = child_by_parent.setdefault(cname, {}).setdefault(child, {})
        for a, info in d["attrs"].items(): add(dst, a, info["type"], info.get("enum"))
        for h in d["helpers"]:
            for a, info in class_reads(h).items(): add(dst, a, info["type"], info.get("enum"))

result = {"classes": {c: class_reads(c) for c in own}, "children": child_reads, "children_by_parent": child_by_parent, "loose": loose,
          "gui": sorted(c for c, parts in classes.items() if any(re.search(r"GuiFrame|CreateGUI|override void DrawHUD|GUIFrame", t) for t, _ in parts))}
json.dump(result, open(out_path, "w", encoding="utf-8"), indent=1)
print("classes:", len(result["classes"]), "child elements:", len(child_reads))
