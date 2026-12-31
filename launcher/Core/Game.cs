using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace MiseryModpack
{
    // The installed game and its folders.
    class Game
    {
        public const string SteamId = "2119830";
        public readonly string Root;
        public Game(string root) { Root = root; }

        public string Win64 => Path.Combine(Root, "MISERY", "Binaries", "Win64");
        public string Ue4ss => Path.Combine(Win64, "ue4ss");
        public string Mods => Path.Combine(Ue4ss, "Mods");
        public string Log => Path.Combine(Ue4ss, "UE4SS.log");

        public static bool IsGame(string folder)
        {
            try { return !string.IsNullOrEmpty(folder) && Directory.Exists(Path.Combine(folder, "MISERY", "Binaries", "Win64")); }
            catch { return false; }
        }

        // Accepts the game's folder or any folder inside it.
        public static string RootOf(string folder)
        {
            for (var place = string.IsNullOrEmpty(folder) ? null : new DirectoryInfo(folder); place != null; place = place.Parent)
                if (IsGame(place.FullName)) return place.FullName;
            return null;
        }

        public static string Find()
        {
            foreach (string steam in SteamFolders())
                foreach (string library in Libraries(steam))
                {
                    string folder = Path.Combine(library, "steamapps", "common", "MISERY");
                    if (IsGame(folder)) return folder;
                }
            return null;
        }

        static IEnumerable<string> SteamFolders()
        {
            var found = new List<string>();
            void Add(RegistryKey root, string key, string name)
            {
                try { using (var place = root.OpenSubKey(key)) if (place?.GetValue(name) is string folder && folder != "") found.Add(folder.Replace('/', '\\')); }
                catch { }
            }
            Add(Registry.CurrentUser, @"Software\Valve\Steam", "SteamPath");
            Add(Registry.LocalMachine, @"SOFTWARE\WOW6432Node\Valve\Steam", "InstallPath");
            Add(Registry.LocalMachine, @"SOFTWARE\Valve\Steam", "InstallPath");
            found.Add(@"C:\Program Files (x86)\Steam");
            return found.Distinct(StringComparer.OrdinalIgnoreCase);
        }

        public static IEnumerable<string> Libraries(string steam)
        {
            var list = new List<string> { steam };
            try
            {
                string text = File.ReadAllText(Path.Combine(steam, "steamapps", "libraryfolders.vdf"));
                foreach (Match match in Regex.Matches(text, "\"path\"\\s+\"([^\"]+)\"")) list.Add(match.Groups[1].Value.Replace(@"\\", @"\"));
            }
            catch { }
            return list;
        }

        public bool HasWorkshopItem(string item)
        {
            if (string.IsNullOrEmpty(item) || !Regex.IsMatch(item, @"^\d+$")) return false;
            var steamapps = Directory.GetParent(Root)?.Parent;
            return steamapps != null && Directory.Exists(Path.Combine(steamapps.FullName, "workshop", "content", SteamId, item));
        }

        public static bool Running
        {
            get
            {
                foreach (string name in new[] { "MISERY-Win64-Shipping", "MISERY" })
                {
                    var found = Process.GetProcessesByName(name);
                    foreach (var one in found) one.Dispose();
                    if (found.Length > 0) return true;
                }
                return false;
            }
        }

        public static void Play()
        {
            try { Shell.Open("steam://rungameid/" + SteamId); }
            catch (Exception problem) { throw new UserProblem("Steam didn't open. Start Steam, then press Play again.", problem); }
        }
    }

    static class Shell
    {
        public static void Open(string target) { Process.Start(new ProcessStartInfo(target) { UseShellExecute = true })?.Dispose(); }
        public static void Folder(string folder) { Directory.CreateDirectory(folder); Open(folder); }
        public static void ShowFile(string file) { Process.Start("explorer.exe", "/select,\"" + file + "\"")?.Dispose(); }

        // Visual Studio Code when it is installed, else Notepad.
        public static void Code(string folder, string file)
        {
            foreach (string place in new[]
            {
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "Microsoft VS Code", "Code.exe"),
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "Microsoft VS Code", "Code.exe"),
            })
                if (File.Exists(place)) { Process.Start(place, "\"" + folder + "\" \"" + file + "\"")?.Dispose(); return; }
            Process.Start("notepad.exe", "\"" + file + "\"")?.Dispose();
        }
    }
}
