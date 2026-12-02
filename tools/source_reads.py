# Which XML attributes the game really reads, per element, from Barotrauma's C# source
# (https://github.com/FakeFishGames/Barotrauma, BarotraumaShared + BarotraumaClient).
#
# An attribute counts as read when:
#   - it is a [Serialize] property of the element's class, its base classes, or a helper class the code builds from the
#     same XML element (new LightSource(element) -> LightSourceParams...), or
#   - its name appears as a string literal or nameof() in the source of those classes (element.GetAttributeFloat("range", ...)).
# Elements whose attributes are free-form (a StatusEffect sets any property it names) are marked "any".
#
# Usage: python tools/source_reads.py <source root> serialize.json reads.json
import sys, os, re, json

src_root, serialize_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]
serialize = json.load(open(serialize_path, encoding="utf-8-sig"))
types = {t["type"]: t for t in serialize["types"]}
by_short = {}
for t in serialize["types"]:
    by_short.setdefault(t["type"].split(".")[-1], t)

# class name -> source text of every file declaring it (partial classes are spread over Shared and Client)
files_of = {}
texts = {}
for root, _, names in os.walk(src_root):
    for n in names:
        if not n.endswith(".cs"):
            continue
        path = os.path.join(root, n)
        text = open(path, encoding="utf-8", errors="ignore").read()
        texts[path] = text
        for cls in re.findall(r"\b(?:class|struct)\s+(\w+)", text):
            files_of.setdefault(cls, set()).add(path)

def chain(short):
    out, t, seen = [], by_short.get(short), set()
    while t and t["type"] not in seen:
        seen.add(t["type"]); out.append(t["type"].split(".")[-1])
        b = t.get("baseType")
        t = types.get(b) or by_short.get((b or "").split(".")[-1])
    return out or [short]

def serialized(cls):
    t = by_short.get(cls)
    return [p["name"].lower() for p in t["properties"]] if t else []

LITERAL = re.compile(r'"([A-Za-z][A-Za-z0-9_]*)"')
NAMEOF = re.compile(r"nameof\((?:\w+\.)*(\w+)\)")      # element.GetAttributeBool(nameof(HideOtherWearables), ...)
HELPER = re.compile(r"new\s+(\w+)\s*\(\s*element\b")

def reads_of(classes, depth=2):
    ser, lit, helpers = {}, set(), []
    for cls in classes:
        for c in chain(cls):
            for p in serialized(c):
                ser.setdefault(p, c)
            for path in files_of.get(c, ()):
                text = texts[path]
                lit.update(x.lower() for x in LITERAL.findall(text))
                lit.update(x.lower() for x in NAMEOF.findall(text))
                if depth > 0:
                    helpers += [h for h in HELPER.findall(text) if h not in classes and h not in helpers]
    # Helper classes built from the same element (LightComponent -> LightSource -> LightSourceParams):
    # their [Serialize] properties and literals
    nested = []
    for h in helpers:
        hs, hl, hh = reads_of([h], depth - 1)
        for p, c in hs.items():
            ser.setdefault(p, c)
        lit |= hl
        nested += [x for x in hh if x not in helpers and x not in nested]
    return ser, lit, helpers + nested

elements = {}
for t in serialize["types"]:
    if ".Items.Components." not in t["type"] or t["declaring"] is not None:
        continue
    names = chain(t["type"].split(".")[-1])
    if "ItemComponent" not in names:
        continue
    ser, lit, helpers = reads_of([names[0]])
    elements[names[0].lower()] = {"serialize": ser, "literals": sorted(lit), "helpers": helpers, "component": True}

# Element -> classes whose code reads it: its own class and the parent that parses it (a <Sprite> is read by Sprite
# and by ItemPrefab/Item, a <Containable> by RelatedItem and ItemContainer...)
HAND = {
    "general": ["ItemPrefab", "Item", "MapEntityPrefab", "MapEntity"], "attack": ["Attack"],
    "decorativesprite": ["DecorativeSprite", "Sprite", "Item", "ItemPrefab"], "damagemodifier": ["DamageModifier"],
    "sprite": ["Sprite", "ItemPrefab", "Item"], "inventoryicon": ["Sprite", "ItemPrefab", "Item"],
    "crosshair": ["Sprite", "RangedWeapon"], "crosshairpointer": ["Sprite", "RangedWeapon"], "sloticon": ["Sprite", "ItemContainer"],
    "lighttexture": ["Sprite", "LightSource", "LightSourceParams"], "lightsprite": ["Sprite", "LightSource", "LightSourceParams"],
    "brokensprite": ["BrokenItemSprite", "Sprite", "ItemPrefab"], "containedsprite": ["ContainedItemSprite", "Sprite", "ItemPrefab"],
    "wearable/sprite": ["WearableSprite", "Sprite", "Wearable"], "body": ["PhysicsBody", "Item", "ItemPrefab"],
    "price": ["PriceInfo", "ItemPrefab"], "price/price": ["PriceInfo", "ItemPrefab"],
    "particleemitter": ["ParticleEmitter", "ParticleEmitterProperties", "Repairable"],
    "fabricate": ["FabricationRecipe", "ItemPrefab"], "fabricate/requireditem": ["FabricationRecipe", "ItemPrefab"],
    "fabricate/requiredskill": ["FabricationRecipe", "Skill", "ItemPrefab"],
    "deconstruct": ["ItemPrefab", "DeconstructItem"], "deconstruct/item": ["DeconstructItem", "ItemPrefab"],
    "explosion": ["Explosion", "Attack"], "requireditems": ["RelatedItem", "ItemComponent"], "containable": ["RelatedItem", "ItemContainer"],
    "sound": ["RoundSound", "ItemComponent", "StatusEffect"], "affliction": ["StatusEffect", "Affliction", "Attack"],
}
for element, classes in HAND.items():
    ser, lit, helpers = reads_of(classes)
    elements[element] = {"serialize": ser, "literals": sorted(lit), "helpers": helpers}

# Names the code builds at runtime, so they aren't literals: $"{mode}OtherWearables", the variant system's variantof
BUILT = {"wearable/sprite": ["hideotherwearables", "alphaclipotherwearables"], "general": ["variantof"]}
for element, names in BUILT.items():
    elements[element]["literals"] = sorted(set(elements[element]["literals"]) | set(names))

# Free-form: any attribute is a property name to set or check
for element in ("statuseffect", "upgrade", "conditional"):
    elements[element] = {"any": True}

json.dump({"elements": elements}, open(out_path, "w", encoding="utf-8"), indent=1)
print("elements:", len(elements))
