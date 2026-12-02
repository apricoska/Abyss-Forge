// Reads [Serialize]/[Editable] attributes on properties from a .NET assembly's metadata (no loading/executing) and prints JSON.
using System.Collections.Immutable;
using System.Reflection.Metadata;
using System.Reflection.Metadata.Ecma335;
using System.Reflection.PortableExecutable;
using System.Text.Json;

var path = args[0];
using var fs = File.OpenRead(path);
using var pe = new PEReader(fs);
var md = pe.GetMetadataReader();
var provider = new Provider(md);

string TypeName(EntityHandle h) => h.Kind switch {
    HandleKind.TypeDefinition => Full(md.GetTypeDefinition((TypeDefinitionHandle)h)),
    HandleKind.TypeReference => md.GetString(md.GetTypeReference((TypeReferenceHandle)h).Name),
    _ => "?" };
string Full(TypeDefinition t) => (t.Namespace.IsNil ? "" : md.GetString(t.Namespace) + ".") + md.GetString(t.Name);
string AttrName(CustomAttribute a) {
    var ctor = a.Constructor;
    if (ctor.Kind == HandleKind.MethodDefinition) return md.GetString(md.GetTypeDefinition(md.GetMethodDefinition((MethodDefinitionHandle)ctor).GetDeclaringType()).Name);
    var mr = md.GetMemberReference((MemberReferenceHandle)ctor);
    return mr.Parent.Kind == HandleKind.TypeReference ? md.GetString(md.GetTypeReference((TypeReferenceHandle)mr.Parent).Name)
         : mr.Parent.Kind == HandleKind.TypeDefinition ? md.GetString(md.GetTypeDefinition((TypeDefinitionHandle)mr.Parent).Name) : "?";
}
object Plain(object v) => v switch { ImmutableArray<CustomAttributeTypedArgument<string>> arr => arr.Select(x => Plain(x.Value)).ToArray(), _ => v };

var types = new List<object>();
foreach (var th in md.TypeDefinitions) {
    var t = md.GetTypeDefinition(th);
    var props = new List<object>();
    foreach (var ph in t.GetProperties()) {
        var p = md.GetPropertyDefinition(ph);
        Dictionary<string, object> serialize = null, editable = null;
        foreach (var ah in p.GetCustomAttributes()) {
            var a = md.GetCustomAttribute(ah);
            var name = AttrName(a);
            if (name != "Serialize" && name != "SerializeAttribute" && name != "Editable" && name != "EditableAttribute") continue;
            CustomAttributeValue<string> v;
            try { v = a.DecodeValue(provider); } catch (Exception e) { Console.Error.WriteLine($"{Full(t)}.{md.GetString(p.Name)}: {e.Message}"); continue; }
            var d = new Dictionary<string, object>();
            for (int i = 0; i < v.FixedArguments.Length; i++) d["arg" + i] = Plain(v.FixedArguments[i].Value);
            foreach (var na in v.NamedArguments) d[na.Name] = Plain(na.Value);
            if (name == "Serialize" || name == "SerializeAttribute") serialize = d; else editable = d;
        }
        if (serialize == null) continue;
        props.Add(new { name = md.GetString(p.Name), type = p.DecodeSignature(provider, null).ReturnType, serialize, editable });
    }
    // Строки, которые код типа загружает (ldstr) — по ним видно атрибуты XML, которые игра читает вручную
    // (element.GetAttributeFloat("range", ...)); вложенные типы (лямбды, итераторы) относятся к внешнему
    var literals = new SortedSet<string>(StringComparer.Ordinal);
    CollectLiterals(t, literals);
    // Component types are kept even without own properties, so inheritance chains stay complete
    if (props.Count == 0 && literals.Count == 0 && !Full(t).Contains(".Items.Components.")) continue;
    if (!t.GetDeclaringType().IsNil && props.Count == 0) continue;
    types.Add(new { type = Full(t), declaring = t.GetDeclaringType().IsNil ? null : Full(md.GetTypeDefinition(t.GetDeclaringType())),
        baseType = t.BaseType.IsNil ? null : TypeName(t.BaseType), properties = props, literals });
}
void CollectLiterals(TypeDefinition t, SortedSet<string> into) {
    foreach (var mh in t.GetMethods()) {
        var m = md.GetMethodDefinition(mh);
        if (m.RelativeVirtualAddress == 0) continue;
        var il = pe.GetMethodBody(m.RelativeVirtualAddress).GetILBytes();
        for (int i = 0; i + 4 < il.Length; i++) {
            if (il[i] != 0x72 || il[i + 4] != 0x70) continue;      // ldstr <токен строки 0x70xxxxxx>
            int offset = il[i + 1] | (il[i + 2] << 8) | (il[i + 3] << 16);
            try {
                var str = md.GetUserString(MetadataTokens.UserStringHandle(offset));
                if (str.Length > 0 && str.Length < 60) into.Add(str);
            } catch { }
        }
    }
    foreach (var nh in t.GetNestedTypes()) CollectLiterals(md.GetTypeDefinition(nh), into);
}

var enums = new Dictionary<string, List<object>>();
foreach (var th in md.TypeDefinitions) {
    var t = md.GetTypeDefinition(th);
    if (t.BaseType.IsNil || TypeName(t.BaseType) != "Enum") continue;
    var names = new List<object>();
    foreach (var fh in t.GetFields()) {
        var f = md.GetFieldDefinition(fh); var n = md.GetString(f.Name);
        if (n == "value__") continue;
        long value = 0; var ch = f.GetDefaultValue();
        if (!ch.IsNil) {
            var c = md.GetConstant(ch); var b = md.GetBlobReader(c.Value);
            value = c.TypeCode switch { ConstantTypeCode.Byte => b.ReadByte(), ConstantTypeCode.SByte => b.ReadSByte(), ConstantTypeCode.Int16 => b.ReadInt16(),
                ConstantTypeCode.UInt16 => b.ReadUInt16(), ConstantTypeCode.Int32 => b.ReadInt32(), ConstantTypeCode.UInt32 => b.ReadUInt32(), ConstantTypeCode.Int64 => b.ReadInt64(), _ => 0 };
        }
        names.Add(new { name = n, value });
    }
    enums[md.GetString(t.Name)] = names;
}
Console.WriteLine(JsonSerializer.Serialize(new { types, enums }, new JsonSerializerOptions { WriteIndented = true, NumberHandling = System.Text.Json.Serialization.JsonNumberHandling.AllowNamedFloatingPointLiterals }));

class Provider : ICustomAttributeTypeProvider<string>, ISignatureTypeProvider<string, object> {
    readonly MetadataReader md;
    public Provider(MetadataReader md) { this.md = md; }
    public string GetPrimitiveType(PrimitiveTypeCode c) => c.ToString();
    public string GetSystemType() => "System.Type";
    public string GetSZArrayType(string e) => e + "[]";
    public string GetTypeFromDefinition(MetadataReader r, TypeDefinitionHandle h, byte k) => r.GetString(r.GetTypeDefinition(h).Name);
    public string GetTypeFromReference(MetadataReader r, TypeReferenceHandle h, byte k) => r.GetString(r.GetTypeReference(h).Name);
    public string GetTypeFromSerializedName(string n) => n;
    public PrimitiveTypeCode GetUnderlyingEnumType(string t) => PrimitiveTypeCode.Int32;
    public bool IsSystemType(string t) => t == "System.Type" || t == "Type";
    public string GetArrayType(string e, ArrayShape s) => e + "[,]";
    public string GetByReferenceType(string e) => e + "&";
    public string GetFunctionPointerType(MethodSignature<string> s) => "fnptr";
    public string GetGenericInstantiation(string g, ImmutableArray<string> a) => g + "<" + string.Join(",", a) + ">";
    public string GetGenericMethodParameter(object c, int i) => "!!" + i;
    public string GetGenericTypeParameter(object c, int i) => "!" + i;
    public string GetModifiedType(string m, string u, bool r) => u;
    public string GetPinnedType(string e) => e;
    public string GetPointerType(string e) => e + "*";
    public string GetTypeFromSpecification(MetadataReader r, object c, TypeSpecificationHandle h, byte k) => "spec";
}
