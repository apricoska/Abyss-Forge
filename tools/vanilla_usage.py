# Counts how often vanilla Barotrauma item definitions use each attribute, per element.
# Keys: "general" (<Item> itself), "<tag>" (anywhere), "item/<tag>" (direct child of <Item>), "<parent>/<tag>".
# "name" is the most common spelling of the element in vanilla files.
# Usage: python tools/vanilla_usage.py "<Barotrauma folder>" vanilla_usage.json
import sys, os, json, collections
import xml.etree.ElementTree as ET

uses = collections.defaultdict(collections.Counter)
count = collections.Counter()
values = collections.defaultdict(lambda: collections.defaultdict(collections.Counter))
spellings = collections.defaultdict(collections.Counter)  # how vanilla files spell each element (StatusEffect, statuseffect...)

def record(key, el):
    count[key] += 1
    spellings[key][el.tag] += 1
    for a, v in el.attrib.items():
        uses[key][a.lower()] += 1
        values[key][a.lower()][v] += 1

def walk(el, parent):
    for c in el:
        if not isinstance(c.tag, str):
            continue
        tag = c.tag.lower()
        record(tag, c)
        record(parent + "/" + tag, c)
        walk(c, tag)

def definitions(root):
    tag = root.tag.lower()
    if tag == "item":
        return [root]
    if tag in ("items", "override"):
        out = []
        for c in root:
            if not isinstance(c.tag, str):
                continue
            if c.tag.lower() == "item":
                out.append(c)
            elif c.tag.lower() == "override":
                out += definitions(c)
        return out
    return []

for dp, dn, fn in os.walk(os.path.join(sys.argv[1], "Content", "Items")):
    for f in fn:
        if f.lower().endswith(".xml"):
            for item in definitions(ET.parse(os.path.join(dp, f)).getroot()):
                record("general", item)
                walk(item, "item")

out = {k: {"count": count[k], "name": spellings[k].most_common(1)[0][0], "attributes": {a: {"uses": n, "values": [v for v, _ in values[k][a].most_common(40)]}
                                              for a, n in uses[k].most_common()}} for k in count}
json.dump(out, open(sys.argv[2], "w", encoding="utf-8"), indent=1)
print("elements:", len(out), " item definitions:", count["general"])
