using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

namespace MiseryModpack
{
    class InstalledMod
    {
        public ModInfo Info;
        public string Folder;
        public bool On;
    }

    // Puts UE4SS (the program that loads mods) and the mods into the game folder, and takes them out again.
    class Installer
    {
        const string RecordName = "MiseryModpack-installed.txt", OffLoader = "dwmapi.dll.off", OffOverride = "override.txt.off";
        readonly Game game;
        readonly Action<string> say;
        public Installer(Game game, Action<string> say) { this.game = game; this.say = say ?? (_ => { }); }

        string Loader => Path.Combine(game.Win64, "dwmapi.dll");
        string Main => Path.Combine(game.Ue4ss, "UE4SS.dll");
        string Record => Path.Combine(game.Ue4ss, RecordName);
        string Work => Path.Combine(game.Ue4ss, "MiseryModpack-work");
        string Override => Path.Combine(game.Win64, "override.txt");
        public bool Ready => File.Exists(Main) && File.Exists(Loader);

        // Turns Windows' own errors into something a player can act on.
        public static T Guard<T>(Func<T> work)
        {
            try { return work(); }
            catch (UnauthorizedAccessException problem) { throw new UserProblem("Windows didn't let the launcher change the game folder. Close MISERY. If that doesn't help, right-click the launcher and pick Run as administrator.", problem); }
            catch (IOException problem) { throw new UserProblem("A file is in use or couldn't be written. Close MISERY and any open mod folders, then try again.\n\n" + problem.Message, problem); }
            catch (InvalidDataException problem) { throw new UserProblem("This zip is damaged. Download it again.", problem); }
        }
        static void Guard(Action work) => Guard(() => { work(); return true; });

        // UE4SS ------------------------------------------------------------------------------

        int MajorVersion()
        {
            try
            {
                using (var stream = new FileStream(game.Log, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                using (var reader = new StreamReader(stream))
                    for (int line = 0; line < 20; line++)
                    {
                        var match = Regex.Match(reader.ReadLine() ?? "", @"UE4SS - v(\d+)\.");
                        if (match.Success) return int.Parse(match.Groups[1].Value);
                    }
            }
            catch { }
            return 0;
        }

        public async Task SetUpUe4ss(FileRef wanted)
        {
            Guard(() => SwitchLoader(true));
            int major = File.Exists(Main) ? MajorVersion() : 0;
            bool tooOld = major > 0 && major < 4;
            if (Ready && !tooOld) return;
            if (wanted == null) throw new UserProblem("The mod list doesn't say where to get UE4SS. Try again later.");
            string zip = await Web.Download(wanted.url, wanted.sha256, "UE4SS " + wanted.version, say).ConfigureAwait(false);
            say("Installing UE4SS...");
            Guard(() => PutUe4ss(zip, tooOld));
            if (!Ready) throw new UserProblem("UE4SS disappeared right after it was installed. That is usually the antivirus. Add an exception for this folder, then press Play again:\n\n" + game.Win64);
        }

        void PutUe4ss(string zip, bool replace)
        {
            string fresh = Path.Combine(Work, "ue4ss");
            Files.DeleteFolder(fresh);
            Files.Unzip(zip, fresh);
            if (!File.Exists(Path.Combine(fresh, "dwmapi.dll")) || !File.Exists(Path.Combine(fresh, "ue4ss", "UE4SS.dll"))) throw new UserProblem("The UE4SS download doesn't have the expected files.");
            bool firstTime = !File.Exists(Main);
            var added = new List<string>();
            foreach (string file in Directory.GetFiles(fresh, "*", SearchOption.AllDirectories))
            {
                string relative = file.Substring(fresh.Length + 1), target = Path.Combine(game.Win64, relative);
                bool exists = File.Exists(target);
                // Mods and settings that are already there belong to someone, so they stay.
                bool personal = relative.StartsWith(Path.Combine("ue4ss", "Mods") + Path.DirectorySeparatorChar) || relative == Path.Combine("ue4ss", "UE4SS-settings.ini");
                if (exists && (personal || !replace)) continue;
                if (exists) File.Copy(target, target + ".old", true);
                Directory.CreateDirectory(Path.GetDirectoryName(target));
                File.Copy(file, target, true);
                if (!exists) added.Add(relative);
            }
            // Only a UE4SS that we installed completely is ours to remove later.
            if (firstTime) File.WriteAllLines(Record, added.OrderBy(name => name, StringComparer.Ordinal));
            Files.DeleteFolder(fresh);
        }

        // On: the game starts with mods. Off: the game starts as if nothing was installed.
        public void SwitchLoader(bool on)
        {
            string offLoader = Path.Combine(game.Win64, OffLoader), offOverride = Path.Combine(game.Win64, OffOverride);
            if (on)
            {
                if (File.Exists(offLoader)) { if (File.Exists(Loader)) File.Delete(offLoader); else File.Move(offLoader, Loader); }
                // Another tool points the loader at its own UE4SS here. Only one can run.
                if (File.Exists(Override)) { if (File.Exists(offOverride)) File.Delete(offOverride); File.Move(Override, offOverride); }
            }
            else if (File.Exists(Loader))
            {
                if (File.Exists(offLoader)) File.Delete(offLoader);
                File.Move(Loader, offLoader);
            }
        }

        // Ctrl+R in the game loads changed mods again. Off by default.
        public bool Reloading
        {
            get { try { return Regex.IsMatch(File.ReadAllText(SettingsIni), @"(?m)^\s*EnableHotReloadSystem\s*=\s*1"); } catch { return false; } }
            set => Guard(() =>
            {
                string text = File.ReadAllText(SettingsIni);
                Files.WriteText(SettingsIni, Regex.Replace(text, @"(?m)^(\s*EnableHotReloadSystem\s*=\s*)\d", "${1}" + (value ? "1" : "0")));
            });
        }
        string SettingsIni => Path.Combine(game.Ue4ss, "UE4SS-settings.ini");

        // Mods -------------------------------------------------------------------------------

        public List<InstalledMod> Installed()
        {
            var list = new List<InstalledMod>();
            if (!Directory.Exists(game.Mods)) return list;
            foreach (string folder in Directory.GetDirectories(game.Mods))
            {
                var info = MyMods.ReadInfo(folder);
                if (info?.from == null) continue;   // not ours
                list.Add(new InstalledMod { Info = info, Folder = folder, On = File.Exists(Path.Combine(folder, "enabled.txt")) });
            }
            return list;
        }

        public void SwitchMod(string id, bool on) => Guard(() =>
        {
            string folder = Path.Combine(game.Mods, id), mark = Path.Combine(folder, "enabled.txt");
            if (!Directory.Exists(folder)) return;
            if (on) { if (!File.Exists(mark)) File.WriteAllText(mark, ""); }
            else if (File.Exists(mark)) File.Delete(mark);
        });

        // Finds the mod inside an unpacked zip: the folder that holds Scripts\main.lua.
        public static string ModFolderIn(string folder)
        {
            if (File.Exists(Path.Combine(folder, "Scripts", "main.lua"))) return folder;
            var inner = Directory.GetDirectories(folder).Where(one => File.Exists(Path.Combine(one, "Scripts", "main.lua"))).ToList();
            if (inner.Count == 1) return inner[0];
            throw new UserProblem(inner.Count == 0 ? "This zip has no MISERY mod in it. A mod has a Scripts folder with a main.lua file." : "This zip has more than one mod in it. Add them one at a time.");
        }

        // Swaps in the new version. The one before it stays in the work folder until the next swap.
        void PutMod(string source, ModInfo info, string from)
        {
            if (!info.Valid) throw new UserProblem("This mod has no proper name or version.");
            string target = Path.Combine(game.Mods, info.id), old = Path.Combine(Work, "old", info.id), fresh = Path.Combine(Work, "new", info.id);
            Files.DeleteFolder(fresh);
            Files.CopyFolder(source, fresh);
            var mine = info.Copy();
            mine.from = from;
            mine.url = mine.sha256 = null;
            Files.WriteText(Path.Combine(fresh, "mod.json"), Json.Write(mine));
            File.WriteAllText(Path.Combine(fresh, "enabled.txt"), "");
            Directory.CreateDirectory(game.Mods);
            bool replaced = Directory.Exists(target);
            if (replaced)
            {
                Files.DeleteFolder(old);
                Directory.CreateDirectory(Path.GetDirectoryName(old));
                Files.MoveFolder(target, old);
            }
            try { Files.MoveFolder(fresh, target); }
            catch
            {
                if (replaced && !Directory.Exists(target)) Files.MoveFolder(old, target);
                throw;
            }
        }

        // listed: the mod's entry in the pack. Without it the zip comes from a friend.
        public void InstallZip(string zip, ModInfo listed, Pack pack = null) => Guard(() =>
        {
            string folder = Path.Combine(Work, "zip");
            Files.DeleteFolder(folder);
            Files.Unzip(zip, folder);
            string source = ModFolderIn(folder);
            var info = listed ?? MyMods.ReadInfo(source) ?? MyMods.Guess(source, Path.GetFileNameWithoutExtension(zip));
            if (listed == null && pack != null && pack.mods.Any(mod => Same(mod.id, info.id))) throw new UserProblem(info.Title + " is already in the modpack, so there is nothing to add.");
            PutMod(source, info, listed != null ? "pack" : "file");
            Files.DeleteFolder(folder);
            say(info.Title + " " + info.version + " installed.");
        });

        public void InstallTest(string folder, ModInfo info) => Guard(() => PutMod(folder, info, "test"));

        public void RemoveMod(string id) => Guard(() =>
        {
            if (!ModInfo.GoodId.IsMatch(id)) return;
            string folder = Path.Combine(game.Mods, id);
            if (MyMods.ReadInfo(folder)?.from != null) Files.DeleteFolder(folder);
        });

        // What pressing Play will do, in words. Empty when everything is in place.
        public List<string> Plan(Pack pack, Settings settings)
        {
            var steps = new List<string>();
            if (!File.Exists(Main) || (!File.Exists(Loader) && !File.Exists(Path.Combine(game.Win64, OffLoader)))) steps.Add("install UE4SS " + pack?.ue4ss?.version);
            var installed = Installed();
            foreach (var mod in pack?.mods ?? new List<ModInfo>())
            {
                if (settings.IsOff(mod)) continue;
                var have = installed.FirstOrDefault(one => Same(one.Info.id, mod.id));
                if (have == null) steps.Add("install " + mod.Title);
                else if (have.Info.from != "test" && have.Info.version != mod.version) steps.Add("update " + mod.Title + " to " + mod.version);
            }
            return steps;
        }
        static bool Same(string a, string b) => string.Equals(a, b, StringComparison.OrdinalIgnoreCase);

        public async Task Prepare(Pack pack, Settings settings)
        {
            await SetUpUe4ss(pack?.ue4ss).ConfigureAwait(false);
            var installed = Installed();
            var listed = pack?.mods ?? new List<ModInfo>();
            foreach (var mod in listed)
            {
                var have = installed.FirstOrDefault(one => Same(one.Info.id, mod.id));
                bool off = settings.IsOff(mod);
                // Your own test copy of a mod wins over the pack's version until you take it out.
                if (!off && (have == null || (have.Info.from != "test" && have.Info.version != mod.version)))
                {
                    string zip = await Web.Download(mod.url, mod.sha256, mod.Title + " " + mod.version, say).ConfigureAwait(false);
                    InstallZip(zip, mod);
                }
                SwitchMod(mod.id, !off);
                OnlyOne(mod, !off, settings);
            }
            foreach (var other in installed.Where(one => !listed.Any(mod => Same(mod.id, one.Info.id))))
            {
                // A mod that left the pack no longer loads. Mods from friends and your own follow their switch.
                bool gone = pack != null && other.Info.from == "pack";
                SwitchMod(other.Info.id, !gone && !settings.IsOff(other.Info));
            }
        }

        // A mod may be on this PC a second time: from the Steam Workshop through the MISERY Mod Hub, or as an older
        // folder under another name. Only the pack's copy may load.
        void OnlyOne(ModInfo mod, bool on, Settings settings) => Guard(() =>
        {
            if (!string.IsNullOrEmpty(mod.workshop)) SwitchInHub(mod.id, !on, settings);
            if (!on || !Directory.Exists(game.Mods)) return;
            foreach (string folder in Directory.GetDirectories(game.Mods))
            {
                string name = Path.GetFileName(folder), main = Path.Combine(folder, "Scripts", "main.lua"), mark = Path.Combine(folder, "enabled.txt");
                if (Same(name, mod.id) || !File.Exists(main)) continue;
                if (!File.ReadAllText(main).Contains("[" + mod.id + "]") && !Same(MyMods.ReadInfo(folder)?.id, mod.id)) continue;
                if (File.Exists(mark)) File.Delete(mark);
                SwitchInList(name);
                say("Switched off a second " + mod.Title + " in the folder " + name + ".");
            }
        });
        // UE4SS also has a list of mods to load, next to the folders.
        void SwitchInList(string name)
        {
            string list = Path.Combine(game.Mods, "mods.txt");
            if (!File.Exists(list)) return;
            string text = File.ReadAllText(list), changed = Regex.Replace(text, @"(?mi)^(\s*" + Regex.Escape(name) + @"\s*:\s*)1", "${1}0");
            if (changed != text) Files.WriteText(list, changed);
        }
        // The Hub keeps the ids of switched-off mods in a file, one per line. What was off before stays off.
        void SwitchInHub(string id, bool load, Settings settings)
        {
            var lines = File.Exists(Places.HubOff) ? File.ReadAllLines(Places.HubOff).Where(line => line.Trim() != "").ToList() : new List<string>();
            bool isOff = lines.Contains(id), ours = settings.hubOff != null && settings.hubOff.Contains(id);
            if (!load && !isOff) { lines.Add(id); if (!ours) (settings.hubOff = settings.hubOff ?? new List<string>()).Add(id); }
            else if (load && isOff && ours) { lines.Remove(id); settings.hubOff.Remove(id); }
            else return;
            Directory.CreateDirectory(Path.GetDirectoryName(Places.HubOff));
            Files.WriteText(Places.HubOff, string.Concat(lines.Select(line => line + "\n")));
            settings.Save();
        }

        // Takes out every mod the launcher put in, and UE4SS when the launcher installed it.
        public string RemoveAll(Settings settings) => Guard(() =>
        {
            foreach (string id in (settings.hubOff ?? new List<string>()).ToList()) SwitchInHub(id, true, settings);
            SwitchLoader(true);
            int mods = 0;
            foreach (var mod in Installed()) { Files.DeleteFolder(mod.Folder); mods++; }
            Files.DeleteFolder(Work);
            string offOverride = Path.Combine(game.Win64, OffOverride);
            if (File.Exists(offOverride) && !File.Exists(Override)) File.Move(offOverride, Override);
            if (!File.Exists(Record)) return mods + " mods removed. UE4SS stays, because something else installed it.";

            // Another tool's mods still need UE4SS.
            var ours = new HashSet<string>(File.ReadAllLines(Record).Where(line => line != "" && !line.Contains("..") && !Path.IsPathRooted(line)), StringComparer.OrdinalIgnoreCase);
            string modsRoot = Path.Combine("ue4ss", "Mods") + Path.DirectorySeparatorChar;
            bool others = Directory.Exists(game.Mods) && Directory.GetDirectories(game.Mods).Any(folder =>
                !ours.Any(line => line.StartsWith(modsRoot + Path.GetFileName(folder) + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)));
            if (others) return mods + " mods removed. UE4SS stays, because other mods in the game folder still use it.";
            foreach (string line in ours) { string file = Path.Combine(game.Win64, line); if (File.Exists(file)) File.Delete(file); }
            foreach (string made in new[] { Record, game.Log, Path.Combine(game.Ue4ss, "cache") })
                if (File.Exists(made)) File.Delete(made); else if (Directory.Exists(made)) Files.DeleteFolder(made);
            RemoveEmpty(game.Ue4ss);
            return mods + " mods and UE4SS removed. The game is as Steam installed it.";
        });
        static void RemoveEmpty(string folder)
        {
            if (!Directory.Exists(folder)) return;
            foreach (string inner in Directory.GetDirectories(folder)) RemoveEmpty(inner);
            if (!Directory.EnumerateFileSystemEntries(folder).Any()) Directory.Delete(folder);
        }

        // Saves ------------------------------------------------------------------------------

        // Copies the saves before every start, when something changed since the last copy. Keeps the newest ten.
        public static void BackUpSaves(string from, string to, Action<string> say)
        {
            try
            {
                if (!Directory.Exists(from)) return;
                var files = Directory.GetFiles(from, "*", SearchOption.AllDirectories).Select(file => new FileInfo(file)).ToList();
                if (files.Count == 0 || files.Sum(file => file.Length) > 1024L * 1024 * 1024) return;
                Directory.CreateDirectory(to);
                var kept = Directory.GetDirectories(to).OrderByDescending(folder => folder, StringComparer.Ordinal).ToList();
                DateTime newest = files.Max(file => file.LastWriteTimeUtc);
                if (kept.Count > 0 && Directory.GetFiles(kept[0], "*", SearchOption.AllDirectories).Select(File.GetLastWriteTimeUtc).DefaultIfEmpty().Max() >= newest) return;
                say("Copying your saves...");
                Files.CopyFolder(from, Path.Combine(to, DateTime.Now.ToString("yyyy-MM-dd HH-mm-ss")));
                foreach (string old in kept.Skip(9)) Files.DeleteFolder(old);
            }
            catch (Exception problem) when (problem is IOException || problem is UnauthorizedAccessException) { say("Your saves couldn't be copied: " + problem.Message); }
        }
    }
}
