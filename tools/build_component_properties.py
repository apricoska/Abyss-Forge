# Builds Data/component_properties.json: for every XML element the editor knows, the list of its settings
# (type, default, description, unit, range, options) used by the typed property forms.
#
# Sources, in order of authority:
#   1. [Serialize] properties read from Barotrauma.dll (real types, defaults and descriptions) — tools/serialize_dump
#   2. How vanilla item XML uses each element (tools/vanilla_usage.py): which settings are common, value suggestions,
#      and the types of elements the game parses by hand (Sprite, Body, Price, Fabricate...). No defaults are
#      claimed for those — the editor shows them as "not set".
#   3. CURATED below: friendly names, units and a few types the data above can't tell.
#   4. Optional: what the game's C# source really reads (tools/source_reads.py). Settings only vanilla XML uses but no code
#      reads are left out and listed under "ignored", child elements no code parses are left out of the part menus,
#      and settings of helper classes built from the same element (LightSource for LightComponent) are added.
#
# Usage (from the project folder; <game> is the Barotrauma folder):
#   dotnet run --project tools/serialize_dump -c Release -- "<game>/Barotrauma.dll" > serialize.json
#   python tools/vanilla_usage.py "<game>" usage.json
#   python tools/source_reads.py <Barotrauma source>/Barotrauma serialize.json reads.json
#   python tools/element_reads.py <Barotrauma source>/Barotrauma serialize.json element_reads.json
#   python tools/build_component_properties.py serialize.json usage.json Data/component_properties.json reads.json element_reads.json
import sys, re, json, hashlib

serialize = json.load(open(sys.argv[1], encoding="utf-8-sig"))
usage = json.load(open(sys.argv[2], encoding="utf-8"))
out_path = sys.argv[3]
reads = json.load(open(sys.argv[4], encoding="utf-8"))["elements"] if len(sys.argv) > 4 else {}
element_reads = json.load(open(sys.argv[5], encoding="utf-8")) if len(sys.argv) > 5 else {}

types = {t["type"]: t for t in serialize["types"]}
by_short = {}
for t in serialize["types"]:
    by_short.setdefault(t["type"].split(".")[-1], t)
enums = {name: {v["value"]: v["name"] for v in values} for name, values in serialize["enums"].items()}

# ---------------------------------------------------------------- curated layer
# Friendly names for components (shown next to the XML name)
ELEMENT_LABELS = {
    "general": "Item", "holdable": "Can be held", "pickable": "Can be picked up", "wearable": "Can be worn",
    "throwable": "Can be thrown", "meleeweapon": "Melee attack", "rangedweapon": "Shoots projectiles",
    "projectile": "Is a projectile", "itemcontainer": "Holds other items", "lightcomponent": "Gives off light",
    "propulsion": "Pushes the user", "repairtool": "Repair or cutting tool", "sprayer": "Sprays liquid",
    "aitarget": "Noticed by AI and sonar", "quality": "Has quality levels", "skillrequirementhint": "Shows a skill hint",
    "powercontainer": "Stores power", "powered": "Uses power", "statuseffect": "Effect", "explosion": "Explosion",
    "attack": "Attack", "particleemitter": "Particles", "sound": "Sound", "body": "Physics body",
    "sprite": "Sprite", "inventoryicon": "Inventory icon", "brokensprite": "Broken sprite",
    "containedsprite": "Sprite when inside a container", "decorativesprite": "Decorative sprite",
    "price": "Price", "price/price": "Store price", "fabricate": "Fabrication recipe",
    "fabricate/requireditem": "Ingredient", "fabricate/requiredskill": "Required skill",
    "deconstruct": "Deconstruction", "deconstruct/item": "Deconstruction output", "wearable/sprite": "Worn sprite",
    "requireditems": "Needs items", "containable": "Accepted item", "upgrade": "Upgrade",
}

# Words missing from the game's own names, for splitting hand-read names like "allowasextracargo"
EXTRA_WORDS = {"indetectable", "invisible", "tinnitus", "falloff", "fallback", "flora", "decal", "emp", "links", "clip",
               "wearables", "orient", "gap", "blame", "equipper", "blocks", "players", "camera", "shake", "hidden",
               "collapse", "depths", "delta", "focusing", "entities", "broken", "exclude", "play", "sounds", "force",
               "cover", "lowpass", "margin", "vision", "obstruct", "inherit", "skills", "timer", "jam", "triggered",
               "underwater", "bubble", "unlock", "recipe", "firing", "offset", "muzzle", "running"}

# Friendly names for settings: "name" for every element, "element.name" for one element only
LABELS = {
    "barrelpos": "Barrel position", "holdpos": "Hold position", "aimpos": "Aim position", "hudpos": "HUD position",
    "userpos": "User position", "empstrength": "EMP strength", "dontcleanup": "Don't clean up",
    "statuseffecttags": "Status effect tags", "maxstacksizecharacterinventory": "Max stack on character",
    "handle1": "Hand 1 position", "handle2": "Hand 2 position", "sourcerect": "Area on texture", "origin": "Pivot",
    "depth": "Draw depth", "suitablefabricators": "Fabricators", "requiredtime": "Crafting time",
    "requiresrecipe": "Needs recipe", "baseprice": "Base price", "storeidentifier": "Store",
    "minavailable": "Min in stock", "maxavailable": "Max in stock", "minleveldifficulty": "Min level difficulty",
    "canbespecial": "Can be on sale", "spritecolor": "Sprite tint", "inventoryiconcolor": "Inventory icon tint",
    "impactsoundtag": "Impact sound", "cargocontaineridentifier": "Cargo container", "msg": "Interaction hint",
    "pickingtime": "Pick-up time", "holdangle": "Hold angle", "premultiplyalpha": "Premultiplied alpha",
    "canflipx": "Can flip horizontally", "canflipy": "Can flip vertically", "chooserandom": "Pick random outputs",
    "commonness": "Chance weight", "outconditionmin": "Min output condition", "outconditionmax": "Max output condition",
    "copycondition": "Copy condition", "usecondition": "Use condition", "mincondition": "Min condition",
    "maxcondition": "Max condition", "amount": "Amount", "time": "Time", "tags": "Tags", "description": "Description",
    "texture": "Texture", "scale": "Scale", "name": "Name", "color": "Tint", "width": "Width", "height": "Height",
    "radius": "Radius", "density": "Density", "friction": "Friction", "restitution": "Bounciness",
    "bodytype": "Body type", "sold": "Sold in stores", "displayname": "Display name", "level": "Skill level",
    "fabricate/requireditem.identifier": "Item", "fabricate/requiredskill.identifier": "Skill",
    "deconstruct/item.identifier": "Item", "fabricate.amount": "Amount made", "deconstruct.amount": "Outputs to pick",
    "tag": "Or any item with tag", "requiredfaction": "Required faction", "multiplier": "Price multiplier",
    "slots": "Slots", "limb": "Limb", "hidelimb": "Hide limb", "nameidentifier": "Name text tag", "variantof": "Variant of",
    "displaynonempty": "Display non-empty", "fabricationlimitmin": "Fabrication limit min",
    "fabricationlimitmax": "Fabrication limit max", "requiredmoney": "Required money",
    "requireddeconstructor": "Required deconstructor", "timeinoutposts": "Time in outposts",
    "buyingpricemodifier": "Buying price modifier", "requiresunlock": "Requires unlock", "mindifficulty": "Min difficulty",
    "outcondition": "Output condition", "movetoslot": "Move to slot", "hidefornontraitors": "Hide for non-traitors",
    "defaultitem": "Default item", "header": "Header", "requiredotheritem": "Required other item",
    "infotextonotheritemmissing": "Info text when other item is missing", "sheetindex": "Sheet index",
    "sheetelementsize": "Sheet element size", "inherittexturescale": "Inherit texture scale",
    "inheritsourcerect": "Inherit area on texture", "inheritorigin": "Inherit pivot", "inheritlimbdepth": "Inherit limb depth",
    "inheritscale": "Inherit scale", "ignorelimbscale": "Ignore limb scale", "hideotherwearables": "Hide other wearables",
    "waterdragcoefficient": "Water drag", "angulardamping": "Angular damping", "lineardamping": "Linear damping",
    "mindensity": "Min density", "maxdensity": "Max density", "gravityscale": "Gravity scale",
    "ignorecollision": "Ignore collision", "offset": "Offset", "requiredfaction": "Required faction",
}

UNITS = {
    "requiredtime": "s", "time": "s", "pickingtime": "s", "reload": "s", "holdangle": "°", "aimangle": "°",
    "width": "px", "height": "px", "radius": "px", "barrelpos": "px", "holdpos": "px", "aimpos": "px",
    "handle1": "px", "handle2": "px", "sourcerect": "px",
}

# Types the vanilla values can't tell on their own
TYPES = {
    "texture": "file", "sourcerect": "rect", "origin": "vector2", "color": "color", "tags": "tags",
    "description": "text", "fabricate/requireditem.identifier": "item", "deconstruct/item.identifier": "item",
    "cargocontaineridentifier": "item", "suitablefabricators": "list",
    "fabricate/requiredskill.identifier": "string",
}
INT_NAMES = {"amount", "baseprice", "minavailable", "maxavailable", "count", "sheetindex", "minleveldifficulty",
             "maxstacksize", "maxstacksizecharacterinventory", "capacity", "fabricationlimitmin", "fabricationlimitmax",
             "requiredmoney", "quality", "mindifficulty"}
RANGES = {"depth": (0, 1, 0.001), "sprite.origin": (None, None, 0.05), "inventoryicon.origin": (None, None, 0.05),
          "friction": (0, None, 0.05), "restitution": (0, 1, 0.05), "commonness": (0, None, 0.1)}
# Defaults we know for elements the game parses by hand
DEFAULTS = {"sprite.origin": "0.5,0.5", "inventoryicon.origin": "0.5,0.5", "price/price.multiplier": "1",
            "fabricate.amount": "1", "fabricate.requiresrecipe": "false", "fabricate/requireditem.amount": "1",
            "deconstruct/item.amount": "1", "deconstruct.chooserandom": "false"}
# Settings the editor fills in elsewhere (header fields)
SKIP = {"general": {"identifier", "name", "category"}}

# Parts every element may hold: effects, requirements, sounds, and the variant/version system's <Upgrade> and <Clear>
UNIVERSAL_CHILDREN = ("statuseffect", "requireditem", "requireditems", "sound", "upgrade", "clear")

# Read by the game but overwritten by another setting, so setting them does nothing
OVERRIDDEN = {
    "lightcomponent.color": "The light's colour comes from Light color (lightcolor); this one is replaced.",
}
# Better descriptions for settings that come from helper classes
HELPER_DESCRIPTIONS = {
    "lightcomponent.offset": "Moves the light texture (a <LightTexture> part) relative to the light, in pixels. It doesn't move the light itself: that's Light offset.",
    "lightcomponent.rotation": "Turns the light texture and light sprite, in degrees.",
    "lightcomponent.directional": "Shines in one direction only: nothing is lit or shadowed behind the light.",
    "lightcomponent.scale": "Extra scale for the light sprite, on top of Light sprite scale.",
}

# ---------------------------------------------------------------- helpers
camel = {}
for t in serialize["types"]:
    for p in t["properties"]:
        camel.setdefault(p["name"].lower(), p["name"])

def split_camel(text):
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])", " ", text).split()

# Words for splitting names the game reads by hand (no CamelCase source): every word of the game's own property, type and enum names
vocabulary = {w.lower() for t in serialize["types"] for p in t["properties"] for w in split_camel(p["name"])}
vocabulary |= {w.lower() for t in serialize["types"] for w in split_camel(t["type"].rsplit(".", 1)[-1])}
vocabulary |= {w.lower() for name, values in serialize["enums"].items() for v in values + [{"name": name}] for w in split_camel(v["name"])}
vocabulary |= EXTRA_WORDS
vocabulary = {w for w in vocabulary if len(w) > 1 and w.isalpha()}

def split_words(name):
    # fewest words that cover the whole name; None if some part isn't a known word
    best = [None] * (len(name) + 1); best[0] = []
    for end in range(1, len(name) + 1):
        for start in range(end):
            if best[start] is not None and name[start:end] in vocabulary:
                if best[end] is None or len(best[start]) + 1 < len(best[end]):
                    best[end] = best[start] + [name[start:end]]
    return best[-1]

def label_of(element, name):
    for key in (element + "." + name, name):
        if key in LABELS:
            return LABELS[key]
    words = split_camel(camel[name]) if name in camel else split_words(name)
    text = " ".join(words).lower() if words else name  # unknown word: the XML name is the most recognizable label
    return text[:1].upper() + text[1:]

def fmt_number(x):
    x = float(x)
    if x != x or x in (float("inf"), float("-inf")):
        raise ValueError("not a finite number")
    if abs(x) < 1e-6:
        return "0"
    r = round(x, 3)
    return str(int(round(r))) if abs(r - round(r)) < 1e-6 else ("%.3f" % r).rstrip("0").rstrip(".")

def fmt_default(value, kind, enum_name):
    if value is None:
        return None
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        if kind == "enum":
            return enums.get(enum_name, {}).get(int(value))
        if value in (float("inf"), float("-inf")):
            return None
        return fmt_number(value)
    if isinstance(value, str):
        parts = [p.strip() for p in value.split(",")]
        try:
            return ",".join(fmt_number(p) for p in parts)
        except ValueError:
            return value.strip()
    return None

def unit_from(description):
    d = description.lower()
    if "in seconds" in d or "(seconds)" in d:
        return "s"
    if "in pixels" in d:
        return "px"
    if "in degrees" in d:
        return "°"
    return None

SERIALIZE_TYPES = {"Single": "float", "Double": "float", "Int32": "int", "Int16": "int", "UInt16": "int", "UInt32": "int",
                   "Byte": "int", "Boolean": "bool", "String": "string", "Identifier": "string", "LocalizedString": "string",
                   "Vector2": "vector2", "Color": "color", "Rectangle": "rect"}

def isfloat(v):
    try:
        float(v)
        return True
    except ValueError:
        return False

def infer_type(name, values):
    values = [v for v in values if v.strip() != ""]
    if not values:
        return "string"
    if all(v.lower() in ("true", "false") for v in values):
        return "bool"
    if all(isfloat(v) for v in values):
        return "int" if name in INT_NAMES else "float"
    parts = [v.split(",") for v in values]
    if all(len(p) == 2 and all(isfloat(x) for x in p) for p in parts):
        return "vector2"
    return "string"

def element_usage(key):
    return usage.get(key, {"count": 0, "attributes": {}})

def serialize_chain(type_entry):
    chain, seen = [], set()
    while type_entry and type_entry["type"] not in seen:
        seen.add(type_entry["type"])
        chain.append(type_entry)
        base = type_entry.get("baseType")
        type_entry = types.get(base) or by_short.get((base or "").split(".")[-1])
    return chain

# ---------------------------------------------------------------- what the code reads, per element
# Settings of a behavior's interface window: they do nothing on behaviors that have no window
GUI_SETTINGS = {"allowuioverlap", "closebyclickingoutsideguiframe", "guiframeoffset", "hudlayer", "hudpriority",
                "linkuitocomponent", "lockguiframeposition", "drawhudwhenequipped"}
# Elements read by code that isn't a [Serialize] class: which parent code reads them (children_by_parent) and which
# classes are built from them
HAND_READS = {
    "general": ([], ["ItemPrefab"]),
    "sprite": ([("ItemPrefab", "sprite"), ("Item", "sprite")], ["Sprite"]),
    "inventoryicon": ([("ItemPrefab", "inventoryicon")], ["Sprite"]),
    "brokensprite": ([("ItemPrefab", "brokensprite")], ["Sprite"]),
    "containedsprite": ([("ItemPrefab", "containedsprite")], ["Sprite"]),
    "decorativesprite": ([("ItemPrefab", "decorativesprite")], ["DecorativeSprite", "Sprite"]),
    "body": ([("Item", "body"), ("ItemPrefab", "body")], ["PhysicsBody"]),
    "price": ([("ItemPrefab", "price")], ["PriceInfo"]),
    "price/price": ([], ["PriceInfo"]),
    "fabricate": ([("ItemPrefab", "fabricate")], ["FabricationRecipe"]),
    "fabricate/requireditem": ([("FabricationRecipe", "requireditem"), ("FabricationRecipe", "item")], []),
    "fabricate/requiredskill": ([("FabricationRecipe", "requiredskill")], []),
    "deconstruct": ([("ItemPrefab", "deconstruct")], []),
    "deconstruct/item": ([("ItemPrefab", "item")], ["DeconstructItem"]),
    "wearable/sprite": ([("Wearable", "sprite")], ["WearableSprite", "Sprite"]),
    "lighttexture": ([("LightSourceParams", "lighttexture")], ["Sprite"]),
}

def code_reads(element):
    """{name: {type, enum?}} the game's code reads for this element, or None when unknown"""
    if not element_reads:
        return None
    out = {}
    def merge(d):
        for k, v in (d or {}).items():
            if k not in out or (not out[k].get("type") and v.get("type")): out[k] = v
    if reads.get(element, {}).get("component"):
        cls = next((t["type"].split(".")[-1] for t in serialize["types"] if t["type"].split(".")[-1].lower() == element), None)
        merge(element_reads["classes"].get(cls))
        return out
    if element in HAND_READS:
        parents, classes = HAND_READS[element]
        for par, child in parents: merge(element_reads["children_by_parent"].get(par, {}).get(child))
        for c in classes: merge(element_reads["classes"].get(c))
        if element == "price/price": merge(element_reads["loose"].get("PriceInfo"))
        # Item's [Serialize] settings are read from the item's XML; its other reads are from submarine save files
        if element == "general": merge({k: v for k, v in element_reads["classes"].get("Item", {}).items() if v.get("type") == "serialize"})
        if element == "wearable/sprite": merge({"hideotherwearables": {"type": "bool"}, "alphaclipotherwearables": {"type": "bool"}})
        return out or None
    name = element.split("/")[-1]
    if name in element_reads["children"]:
        merge(element_reads["children"][name])
        cls = next((t["type"].split(".")[-1] for t in serialize["types"] if t["type"].split(".")[-1].lower() == name), None)
        if cls: merge(element_reads["classes"].get(cls))
        return out
    return None

def has_gui(element):
    info = reads.get(element, {})
    if not info.get("component"):
        return True
    t = by_short.get(next((x["type"].split(".")[-1] for x in serialize["types"] if x["type"].split(".")[-1].lower() == element), ""))
    gui = set(element_reads.get("gui", []))
    while t:
        short = t["type"].split(".")[-1]
        if short not in ("ItemComponent", "Powered") and short in gui:
            return True
        b = t.get("baseType")
        t = types.get(b) or by_short.get((b or "").split(".")[-1])
    return False

# Kept when the [Serialize]/literal check or the parsed code says the game reads it; unknown elements keep everything
# Checked by hand in the source: vanilla items set these, but the game reads them only on other elements
# (<Item price> is <SwappableItem price>; width/height/type belong to child elements; nothing reads an item's depth)
CONFIRMED_DEAD = {"general": {"price", "width", "height", "type", "depth"}}

# A setting only vanilla items use is kept when the literal scan or the parsed code finds the game reading it; the parsed
# code can miss reads through unusual variable names, so on its own it only adds settings, it never removes them
def read_somewhere(element, name, from_code):
    if name in CONFIRMED_DEAD.get(element, ()):
        return False
    info = reads.get(element)
    if info and info.get("any"):
        return True
    if info is None:
        return True
    if from_code is not None and name in from_code:
        return True
    return info is not None and is_read(element, name)

CODE_TYPES = {"float": "float", "int": "int", "bool": "bool", "vector2": "vector2", "color": "color", "string": "string"}

def is_read(element, name):
    info = reads.get(element)
    if not info or info.get("any"):
        return True
    if name in info["serialize"] or name in info["literals"]:
        return True
    base = re.sub(r"\d+$", "", name)          # handle1, handle2 <- "handle" + i
    return base != name and base in info["literals"]

# Helper classes a component builds from its own element (LightComponent -> LightSource -> LightSourceParams)
def helper_types(element):
    info = reads.get(element, {})
    if not info.get("component"):
        return []
    out = []
    for h in info.get("helpers", []):
        for t in serialize_chain(by_short[h]) if h in by_short else []:
            if t not in out:
                out.append(t)
    return out

def build(element, type_entries, usage_key):
    used = element_usage(usage_key)
    count = max(used["count"], 1)
    props = {}
    ignored = {}
    type_entries = type_entries + [t for t in helper_types(element) if t not in type_entries]
    from_code = code_reads(element)
    gui = has_gui(element)
    for t in type_entries:
        for p in t["properties"]:
            name = p["name"].lower()
            if name in props or name in SKIP.get(element, ()):
                continue
            if not gui and name in GUI_SETTINGS:
                ignored[name] = "Only matters for behaviors with their own window on screen; this one has none."
                continue
            s, e = p["serialize"], p.get("editable") or {}
            ctype = p["type"]
            kind = SERIALIZE_TYPES.get(ctype, "enum" if ctype in enums else "string")
            prop = {"name": name, "label": label_of(element, name), "type": kind}
            default = fmt_default(s.get("arg0"), kind, ctype)
            # Many positions and colors are declared as strings ("0,0", "1,1,1,1") — the default tells what they hold
            if kind == "string" and default and all(isfloat(x) for x in default.split(",")):
                n = len(default.split(","))
                if n == 2:
                    kind = prop["type"] = "vector2"
                elif n == 4 and "color" in name:
                    kind = prop["type"] = "color"
            if default is not None:
                prop["default"] = default
            if s.get("arg2"):
                prop["description"] = s["arg2"]
            if kind == "enum":
                prop["options"] = [n for _, n in sorted(enums[ctype].items())]
            for lo, hi in (("MinValueFloat", "MaxValueFloat"), ("MinValueInt", "MaxValueInt")):
                for k, out in ((lo, "min"), (hi, "max")):
                    v = e.get(k)
                    if isinstance(v, (int, float)) and abs(v) < 1e9:
                        prop[out] = v
            if isinstance(e.get("ValueStep"), (int, float)) and e["ValueStep"] > 0:
                prop["step"] = e["ValueStep"]
            unit = unit_from(prop.get("description", ""))
            if unit:
                prop["unit"] = unit
            props[name] = prop
    for name, info in used["attributes"].items():
        if name in props or name in SKIP.get(element, ()):
            continue
        if not read_somewhere(element, name, from_code):
            ignored[name] = "No game code reads it (older items still carry it)."
            continue
        prop = {"name": name, "label": label_of(element, name), "type": infer_type(name, info["values"])}
        if prop["type"] == "float" and all(re.fullmatch(r"-?\d+", v) for v in info["values"] if v):
            prop["step"] = 1
        if prop["type"] == "string" and 1 < len(info["values"]) <= 12 and info["uses"] >= 5:
            prop["suggestions"] = info["values"]
        props[name] = prop
    for name, prop in props.items():
        key = element + "." + name
        for table, field in ((TYPES, "type"), (UNITS, "unit"), (DEFAULTS, "default")):
            if key in table:
                prop[field] = table[key]
            elif name in table and field != "default":
                prop[field] = table[name]
        if name in ("suitablefabricators", "storeidentifier") or key == "fabricate/requiredskill.identifier":
            values = set()
            for v in used["attributes"].get(name, {}).get("values", []):
                values.update(x.strip() for x in v.split(",") if x.strip())
            prop["suggestions"] = sorted(values)
        rng = RANGES.get(key) or RANGES.get(name)
        if rng:
            for value, field in zip(rng, ("min", "max", "step")):
                if value is not None:
                    prop[field] = value
        uses = used["attributes"].get(name, {}).get("uses", 0)
        prop["uses"] = uses
    # Settings known only from vanilla items: the code tells the real type (a choice list rather than text)
    if from_code:
        for name, prop in props.items():
            info = from_code.get(name, {})
            if info.get("type") == "enum" and info.get("enum") in enums and prop["type"] == "string":
                prop["type"] = "enum"; prop["options"] = [n for _, n in sorted(enums[info["enum"]].items())]; prop.pop("suggestions", None)
            elif info.get("type") in ("float", "int", "bool", "vector2", "color") and prop["type"] != info["type"] and "default" not in prop:
                prop["type"] = CODE_TYPES[info["type"]]; prop.pop("suggestions", None)
    # Settings the code reads that neither [Serialize] nor vanilla items show: add them, typed from the code
    if from_code and not reads.get(element, {}).get("any"):
        for name, info in from_code.items():
            if name in props or name in ignored or name in SKIP.get(element, ()) or info.get("type") == "serialize":
                continue
            if not gui and name in GUI_SETTINGS:
                continue
            kind = CODE_TYPES.get(info.get("type") or "", "string")
            prop = {"name": name, "label": label_of(element, name), "type": kind, "uses": 0, "from_code": True}
            if info.get("type") == "enum" and info.get("enum") in enums:
                prop["type"] = "enum"; prop["options"] = [n for _, n in sorted(enums[info["enum"]].items())]
            props[name] = prop
    elif from_code and reads.get(element, {}).get("any"):
        for name, info in from_code.items():
            if name in props or info.get("type") == "serialize": continue
            kind = CODE_TYPES.get(info.get("type") or "", "string")
            props[name] = {"name": name, "label": label_of(element, name), "type": kind, "uses": 0, "from_code": True}
            if info.get("type") == "enum" and info.get("enum") in enums:
                props[name]["type"] = "enum"; props[name]["options"] = [n for _, n in sorted(enums[info["enum"]].items())]
    for name in list(props):
        key = element + "." + name
        if key in OVERRIDDEN:
            ignored[name] = OVERRIDDEN[key]; del props[name]
        elif key in HELPER_DESCRIPTIONS:
            props[name]["description"] = HELPER_DESCRIPTIONS[key]
    ordered = sorted(props.values(), key=lambda p: (-p["uses"], p["label"]))
    # "Common" settings are shown up front: those at least 15% of vanilla uses set (max 12), or the 6 most used
    common_count = max(min(sum(1 for p in ordered if p["uses"] / count >= 0.15), 12), min(6, sum(1 for p in ordered if p["uses"] > 0)))
    for i, p in enumerate(ordered):
        p["common"] = i < common_count
        if p["uses"] > 0 and count > 0:
            p["vanilla"] = max(1, round(p["uses"] * 100 / count))   # % of vanilla uses of this element that set it
        del p["uses"]
        p.pop("from_code", None)
    out = {"label": ELEMENT_LABELS.get(element, label_of(element, element)), "vanilla_uses": used["count"], "properties": ordered}
    if ignored:
        out["ignored"] = [{"name": n, "label": label_of(element, n), "reason": r} for n, r in sorted(ignored.items())]
    return out

# ---------------------------------------------------------------- elements
elements = {}
components = [t for t in serialize["types"] if ".Items.Components." in t["type"] and t["declaring"] is None]
for t in components:
    chain = serialize_chain(t)
    if not any(c["type"].endswith(".ItemComponent") for c in chain):
        continue
    short = t["type"].split(".")[-1]
    elements[short.lower()] = build(short.lower(), chain, short.lower())

for type_name, element in (("ItemPrefab", "general"), ("Attack", "attack"), ("ParticleEmitterProperties", "particleemitter"),
                           ("DecorativeSprite", "decorativesprite"), ("DamageModifier", "damagemodifier")):
    elements[element] = build(element, serialize_chain(by_short[type_name]), element)

# Elements the game reads by hand: settings come from vanilla usage + curated layer
for element, usage_key in (("sprite", "item/sprite"), ("inventoryicon", "item/inventoryicon"), ("brokensprite", "brokensprite"),
                           ("containedsprite", "containedsprite"), ("body", "item/body"), ("price", "item/price"),
                           ("price/price", "price/price"), ("fabricate", "item/fabricate"),
                           ("fabricate/requireditem", "fabricate/requireditem"), ("fabricate/requiredskill", "fabricate/requiredskill"),
                           ("deconstruct", "item/deconstruct"), ("deconstruct/item", "deconstruct/item"),
                           ("wearable/sprite", "wearable/sprite"), ("statuseffect", "statuseffect"), ("explosion", "explosion"),
                           ("requireditems", "requireditems"), ("containable", "containable"), ("affliction", "affliction"),
                           ("crosshair", "crosshair"), ("crosshairpointer", "crosshairpointer"), ("sloticon", "sloticon"),
                           ("lighttexture", "lighttexture")):
    if element not in elements:
        elements[element] = build(element, [], usage_key)

# Elements the editor didn't know yet (SpawnItem, Affliction, SubContainer…): built from what their code reads
for name in sorted(element_reads.get("children", {})):
    if name not in elements and name in usage:
        elements[name] = build(name, [], name)

# Child elements vanilla items put inside each element (for "Add part" menus), most used first
for element, info in elements.items():
    parent = element.split("/")[-1]
    if "/" in element and parent == "item":     # <Item> inside <Deconstruct> is an output, not an item: no parts
        continue
    children = [(usage[k]["count"], usage[k]["name"]) for k in usage if k.startswith(parent + "/") and usage[k]["count"] >= 2]
    # Only parts the parent's code parses (case "lighttexture": ...); the rest of what old items carry is dropped
    known = reads.get(parent) or reads.get(element)
    if known and not known.get("any"):
        # ItemPrefab reads some parts of components itself (<LevelResource><Commonness>)
        literals = set(known["literals"]) | (set(reads["general"]["literals"]) if known.get("component") and "general" in reads else set())
        kept = [(c, n) for c, n in children if n.lower() in literals or n.lower() in UNIVERSAL_CHILDREN]
        dropped = sorted({n.lower() for c, n in children if (c, n) not in kept})
        if dropped:
            info["ignored_children"] = dropped
        children = kept
    if children:
        info["children"] = [{"name": n, "uses": c} for c, n in sorted(children, key=lambda x: -x[0])[:12]]

# Tag suggestions: the tags vanilla items use most
tag_counts = {}
for value in usage["general"]["attributes"]["tags"]["values"]:
    for tag in value.split(","):
        if tag.strip():
            tag_counts[tag.strip()] = tag_counts.get(tag.strip(), 0) + 1
for prop in elements["general"]["properties"]:
    if prop["name"] == "tags":
        prop["suggestions"] = sorted(tag_counts, key=lambda t: -tag_counts[t])

result = {
    "generated_from": {"barotrauma_dll_types": len(serialize["types"]), "vanilla_item_definitions": usage["general"]["count"]},
    "elements": dict(sorted(elements.items())),
}
json.dump(result, open(out_path, "w", encoding="utf-8"), indent=1, ensure_ascii=False)
print("elements:", len(elements), " settings:", sum(len(e["properties"]) for e in elements.values()))
