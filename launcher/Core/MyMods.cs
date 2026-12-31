using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text.RegularExpressions;

namespace MiseryModpack
{
    class Template
    {
        public string Key, Title, About;
        public string[] Kit;
        public static readonly Template[] All =
        {
            new Template { Key = "message", Title = "Message on screen", About = "Shows a note when your save loads. The easiest one to start with.", Kit = new[] { "misery", "progress" } },
            new Template { Key = "menu", Title = "Page in the Escape menu", About = "A button below Settings with its own page and switches.", Kit = new[] { "misery", "progress", "menu" } },
            new Template { Key = "empty", Title = "Empty", About = "Only the part that every mod needs.", Kit = new[] { "misery", "progress" } },
        };
    }

    // The mods you make yourself. They live in Documents\MISERY Mods, one folder each.
    static class MyMods
    {
        public static ModInfo ReadInfo(string folder)
        {
            try
            {
                var info = Json.Read<ModInfo>(File.ReadAllText(Path.Combine(folder, "mod.json")));
                return info != null && info.Valid ? info : null;
            }
            catch { return null; }
        }
        public static void WriteInfo(string folder, ModInfo info)
        {
            var clean = info.Copy();
            clean.from = clean.url = clean.sha256 = null;
            Files.WriteText(Path.Combine(folder, "mod.json"), Json.Write(clean));
        }

        // For a zip without mod.json: names it after its folder, or after the file.
        public static ModInfo Guess(string folder, string fileName)
        {
            string name = Path.GetFileName(folder.TrimEnd('\\', '/'));
            if (name.Equals("zip", StringComparison.OrdinalIgnoreCase)) name = fileName;
            string id = IdFrom(name);
            if (!ModInfo.GoodId.IsMatch(id)) throw new UserProblem("This mod needs a mod.json file with its name in it.");
            return new ModInfo { id = id, name = name, version = "1.0.0" };
        }

        // "Vote skip!" becomes "VoteSkip"
        public static string IdFrom(string name)
        {
            var words = Regex.Matches(RemoveMarks(name ?? ""), "[A-Za-z0-9]+").Cast<Match>().Select(word => char.ToUpperInvariant(word.Value[0]) + word.Value.Substring(1));
            string id = string.Concat(words);
            return id.Length > 40 ? id.Substring(0, 40) : id;
        }
        static string RemoveMarks(string text) => new string(text.Normalize(System.Text.NormalizationForm.FormD).Where(c => char.GetUnicodeCategory(c) != System.Globalization.UnicodeCategory.NonSpacingMark).ToArray());

        public static List<KeyValuePair<string, ModInfo>> All(string root)
        {
            var list = new List<KeyValuePair<string, ModInfo>>();
            if (!Directory.Exists(root)) return list;
            foreach (string folder in Directory.GetDirectories(root))
            {
                var info = File.Exists(Path.Combine(folder, "Scripts", "main.lua")) ? ReadInfo(folder) : null;
                if (info != null) list.Add(new KeyValuePair<string, ModInfo>(folder, info));
            }
            return list.OrderBy(pair => pair.Value.Title, StringComparer.CurrentCultureIgnoreCase).ToList();
        }

        static string Resource(string name)
        {
            using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(name))
            using (var reader = new StreamReader(stream ?? throw new InvalidOperationException("missing " + name)))
                return reader.ReadToEnd();
        }

        static string FolderFor(string root, string id)
        {
            string folder = Path.Combine(root, id);
            if (Directory.Exists(folder)) throw new UserProblem("You already have a mod called " + id + ". Pick another name.");
            return folder;
        }

        public static string Create(string root, string name, string author, Template template)
        {
            name = Regex.Replace(name ?? "", @"[\r\n\t]+", " ").Trim();
            string id = IdFrom(name);
            if (!ModInfo.GoodId.IsMatch(id)) throw new UserProblem("The name needs at least two letters, and it has to start with a letter from A to Z.");
            string folder = FolderFor(root, id), scripts = Path.Combine(folder, "Scripts");
            Directory.CreateDirectory(scripts);
            string LuaText(string text) => text.Replace("\\", "\\\\").Replace("\"", "\\\"");
            string main = Resource("template." + template.Key + ".lua").Replace("{{ID}}", id).Replace("{{NAME}}", LuaText(name));
            File.WriteAllText(Path.Combine(scripts, "main.lua"), main);
            foreach (string part in template.Kit) File.WriteAllText(Path.Combine(scripts, part + ".lua"), Resource("kit." + part + ".lua"));
            File.WriteAllText(Path.Combine(folder, "LICENSE-ThirdParty.txt"), Resource("kit.LICENSE-ThirdParty.txt"));
            WriteInfo(folder, new ModInfo { id = id, name = name, version = "1.0.0", by = string.IsNullOrWhiteSpace(author) ? null : author.Trim(), description = template.About });
            return folder;
        }

        // A pack mod to change. It keeps its name, so your version can replace the pack's.
        public static string CopyOf(string root, string zip, ModInfo mod)
        {
            string folder = FolderFor(root, mod.id), work = Path.Combine(root, ".unpack");
            Files.DeleteFolder(work);
            Files.Unzip(zip, work);
            Files.CopyFolder(Installer.ModFolderIn(work), folder);
            Files.DeleteFolder(work);
            WriteInfo(folder, mod);
            return folder;
        }

        public static string SharedFolder(string root) => Path.Combine(root, "Shared");

        // Writes the new version into the mod and packs it. Returns the zip.
        public static string Share(string root, string folder, string version, IEnumerable<string> notes)
        {
            if (!ModInfo.GoodVersion.IsMatch(version ?? "")) throw new UserProblem("The version has to look like 1.0.0");
            var info = ReadInfo(folder) ?? throw new UserProblem("The mod.json file of this mod can't be read.");
            var lines = notes.Select(line => line.Trim()).Where(line => line != "").ToList();
            info.version = version;
            info.changes = (info.changes ?? new List<Change>()).Where(change => change.version != version).ToList();
            info.changes.Insert(0, new Change { version = version, notes = lines });
            WriteInfo(folder, info);
            string own = Path.Combine(folder, "Scripts", "version.lua");
            if (File.Exists(own) && Regex.IsMatch(File.ReadAllText(own).Trim(), "^return \"[\\d.]+\"$")) File.WriteAllText(own, "return \"" + version + "\"\n");

            string work = Path.Combine(root, ".pack"), copy = Path.Combine(work, info.id), zip = Path.Combine(SharedFolder(root), info.id + "-" + version + ".zip");
            Files.DeleteFolder(work);
            Files.CopyFolder(folder, copy);
            File.WriteAllText(Path.Combine(copy, "enabled.txt"), "");
            Files.Zip(copy, zip);
            Files.DeleteFolder(work);
            return zip;
        }

        // Launchers only notice a mod whose number changed, so a new version needs a higher one.
        public static void CheckNewer(string id, string version, string packText)
        {
            var listed = Pack.Parse(packText).mods.FirstOrDefault(mod => mod.id.Equals(id, StringComparison.OrdinalIgnoreCase));
            if (listed != null && Versions.Compare(version, listed.version) <= 0)
                throw new UserProblem("The modpack already has version " + listed.version + ". Give yours a higher number, such as " + Versions.Next(listed.version) + ".");
        }

        // A folder to drag onto GitHub: the new mod list, and the mod's file in "mods".
        public static string ForGitHub(string root, string folder, string zip, string packText)
        {
            var info = ReadInfo(folder) ?? throw new UserProblem("The mod.json file of this mod can't be read.");
            var pack = Pack.Parse(packText);
            var listed = pack.mods.FirstOrDefault(mod => mod.id.Equals(info.id, StringComparison.OrdinalIgnoreCase));
            var entry = info.Copy();
            entry.from = null;
            entry.url = "mods/" + Path.GetFileName(zip);
            entry.sha256 = Files.Hash(zip);
            if (listed != null) pack.mods[pack.mods.IndexOf(listed)] = entry; else pack.mods.Add(entry);
            string upload = Path.Combine(SharedFolder(root), "For GitHub");
            Files.DeleteFolder(upload);
            Directory.CreateDirectory(Path.Combine(upload, "mods"));
            Files.WriteText(Path.Combine(upload, "pack.json"), Json.Write(pack));
            File.Copy(zip, Path.Combine(upload, "mods", Path.GetFileName(zip)));
            return upload;
        }
    }
}
