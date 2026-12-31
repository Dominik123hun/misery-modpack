using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace MiseryModpack
{
    // A problem the user can do something about. Its text is shown as it is.
    class UserProblem : Exception { public UserProblem(string text, Exception inner = null) : base(text, inner) { } }

    class Change { public string version; public List<string> notes; }

    // One mod: as listed in pack.json, and as mod.json inside the mod's own folder.
    class ModInfo
    {
        public string id, name, version, by, description, who, workshop, url, sha256;
        public string from;   // only in the game folder: "pack", "file" (from a friend) or "test" (your own)
        public bool? early;   // a first test: switched off until the player wants it
        public List<Change> changes;

        public static readonly Regex GoodId = new Regex(@"^[A-Za-z][A-Za-z0-9_]{1,39}$");
        public static readonly Regex GoodVersion = new Regex(@"^\d{1,5}(\.\d{1,5}){1,3}$");
        public bool Valid => id != null && GoodId.IsMatch(id) && version != null && GoodVersion.IsMatch(version);
        public string Title => string.IsNullOrWhiteSpace(name) ? id : name;
        public ModInfo Copy() => (ModInfo)MemberwiseClone();
    }

    class FileRef { public string version, url, sha256; }

    class Pack
    {
        public int format;
        public string name;
        public FileRef launcher, ue4ss;
        public List<ModInfo> mods;

        public static Pack Parse(string text)
        {
            Pack pack;
            try { pack = Json.Read<Pack>(text); }
            catch (Exception problem) { throw new UserProblem("The mod list couldn't be read. Try again in a few minutes.", problem); }
            if (pack == null || pack.mods == null) throw new UserProblem("The mod list couldn't be read. Try again in a few minutes.");
            if (pack.format > 1) throw new UserProblem("The mod list is made for a newer launcher. Download the launcher again.");
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            pack.mods = pack.mods.Where(mod => mod != null && mod.Valid && Web.GoodHash(mod.sha256) && !string.IsNullOrEmpty(mod.url) && seen.Add(mod.id)).ToList();
            return pack;
        }
    }

    class Settings
    {
        public string game, author, packUrl, updatedTo;   // updatedTo: the launcher file that was put in last
        public List<string> off = new List<string>(), on = new List<string>();   // mods the player switched himself
        public List<string> hubOff = new List<string>();   // mods that the launcher switched off in the MISERY Mod Hub

        public static Settings Load()
        {
            try { return Json.Read<Settings>(File.ReadAllText(Places.SettingsFile)) ?? new Settings(); }
            catch { return new Settings(); }
        }
        public void Save()
        {
            Directory.CreateDirectory(Places.Data);
            Files.WriteText(Places.SettingsFile, Json.Write(this));
        }
        static bool Has(List<string> list, string id) => list != null && list.Contains(id, StringComparer.OrdinalIgnoreCase);
        public bool IsOff(ModInfo mod) => Has(off, mod.id) || mod.early == true && !Has(on, mod.id);
        public void SetOff(string id, bool value)
        {
            List<string> Without(List<string> list) => (list ?? new List<string>()).Where(other => !other.Equals(id, StringComparison.OrdinalIgnoreCase)).ToList();
            off = Without(off);
            on = Without(on);
            (value ? off : on).Add(id);
        }
    }

    static class Places
    {
        public const string Repo = "https://github.com/Dominik123hun/misery-modpack";
        public const string PackUrl = "https://raw.githubusercontent.com/Dominik123hun/misery-modpack/main/pack.json";
        public const string FreshPackUrl = "https://api.github.com/repos/Dominik123hun/misery-modpack/contents/pack.json?ref=main";

        public static string Data => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "MiseryModpack");
        public static string SettingsFile => Path.Combine(Data, "settings.json");
        public static string PackCache => Path.Combine(Data, "pack.json");
        public static string Downloads => Path.Combine(Data, "downloads");
        public static string Backups => Path.Combine(Data, "Save backups");
        public static string MyMods => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "MISERY Mods");
        public static string HubOff => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MISERY", "Saved", "MiseryMods.hub.disabled.txt");
        public static string Saves => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MISERY", "Saved", "SaveGames");
    }

    static class Versions
    {
        public static int Compare(string a, string b)
        {
            int[] x = Parts(a), y = Parts(b);
            for (int i = 0; i < Math.Max(x.Length, y.Length); i++)
            {
                int left = i < x.Length ? x[i] : 0, right = i < y.Length ? y[i] : 0;
                if (left != right) return left.CompareTo(right);
            }
            return 0;
        }
        static int[] Parts(string text) => (text ?? "").Split('.').Select(part => int.TryParse(part, out int n) ? n : 0).ToArray();
        public static string Next(string version)
        {
            var parts = Parts(version);
            if (parts.Length == 0) return "1.0.0";
            parts[parts.Length - 1]++;
            return string.Join(".", parts);
        }
    }

    static class Json
    {
        public static T Read<T>(string text) => new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.Deserialize<T>(text.TrimStart('\uFEFF'));

        // Written by hand, so the files stay readable and empty fields are left out.
        public static string Write(object value)
        {
            var text = new StringBuilder();
            Add(text, value, 0);
            return text.Append("\n").ToString();
        }
        static void Add(StringBuilder text, object value, int depth)
        {
            string line = "\n" + new string(' ', depth * 2 + 2), end = "\n" + new string(' ', depth * 2);
            if (value == null) text.Append("null");
            else if (value is string word) Quote(text, word);
            else if (value is bool flag) text.Append(flag ? "true" : "false");
            else if (value is int || value is long || value is double || value is decimal) text.Append(Convert.ToString(value, CultureInfo.InvariantCulture));
            else if (value is IEnumerable list)
            {
                int count = 0;
                text.Append("[");
                foreach (object item in list) { text.Append(count++ > 0 ? "," : "").Append(line); Add(text, item, depth + 1); }
                text.Append(count > 0 ? end : "").Append("]");
            }
            else
            {
                int count = 0;
                text.Append("{");
                foreach (var field in value.GetType().GetFields(BindingFlags.Public | BindingFlags.Instance))
                {
                    object inner = field.GetValue(value);
                    if (inner == null) continue;
                    text.Append(count++ > 0 ? "," : "").Append(line);
                    Quote(text, field.Name);
                    text.Append(": ");
                    Add(text, inner, depth + 1);
                }
                text.Append(count > 0 ? end : "").Append("}");
            }
        }
        static void Quote(StringBuilder text, string word)
        {
            text.Append('"');
            foreach (char c in word)
            {
                if (c == '"' || c == '\\') text.Append('\\').Append(c);
                else if (c == '\n') text.Append("\\n");
                else if (c == '\r') text.Append("\\r");
                else if (c == '\t') text.Append("\\t");
                else if (c < ' ') text.Append("\\u").Append(((int)c).ToString("x4"));
                else text.Append(c);
            }
            text.Append('"');
        }
    }
}
