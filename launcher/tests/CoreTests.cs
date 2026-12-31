// Runs the launcher's core against a pretend Steam folder. Build and run: launcher/tests/run.sh
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Threading.Tasks;
using MiseryModpack;

static class CoreTests
{
    static int failed;
    static string root;
    static void Check(bool good, string what) { if (!good) failed++; Console.WriteLine((good ? "ok    " : "FAIL  ") + what); }
    static string Problem(Action run) { try { run(); return null; } catch (UserProblem problem) { return problem.Message; } catch (AggregateException many) when (many.InnerException is UserProblem) { return many.InnerException.Message; } }
    static string P(params string[] parts) => Path.Combine(new[] { root }.Concat(parts).ToArray());

    static Game FreshGame(string name)
    {
        string game = P(name, "steamapps", "common", "MISERY");
        Directory.CreateDirectory(Path.Combine(game, "MISERY", "Binaries", "Win64"));
        File.WriteAllText(Path.Combine(game, "MISERY", "Binaries", "Win64", "MISERY-Win64-Shipping.exe"), "game");
        return new Game(game);
    }
    static string[] Everything(string folder) => Directory.GetFiles(folder, "*", SearchOption.AllDirectories).Select(file => file.Substring(folder.Length)).OrderBy(x => x, StringComparer.Ordinal).ToArray();
    static string EvilZip(string name, string entry)
    {
        string zip = P(name);
        using (var archive = ZipFile.Open(zip, ZipArchiveMode.Create))
            foreach (string one in new[] { "Evil/Scripts/main.lua", entry }) using (var w = new StreamWriter(archive.CreateEntry(one).Open())) w.Write("x");
        return zip;
    }

    static int Main(string[] args)
    {
        string repo = args[0];
        root = Path.Combine(Path.GetTempPath(), "modpack-test-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(root);
        try { Run(repo); } finally { Directory.Delete(root, true); }
        Console.WriteLine(failed == 0 ? "all good" : failed + " FAILED");
        return failed;
    }

    static void Run(string repo)
    {
        var said = new List<string>();
        var settings = new Settings { packUrl = Environment.GetEnvironmentVariable("PACK_URL") };
        string text = File.ReadAllText(Path.Combine(repo, "pack.json"));
        var pack = Pack.Parse(text);
        // The files come from the repo folder; the download code finds them by checksum in its own folder.
        Directory.CreateDirectory(Places.Downloads);
        foreach (var mod in pack.mods) File.Copy(Path.Combine(repo, mod.url), Path.Combine(Places.Downloads, mod.sha256.Substring(0, 16) + ".zip"), true);
        foreach (var mod in pack.mods) mod.url = "https://example.invalid/" + mod.url;
        Check(pack.mods.Count >= 2, "the mod list reads");
        Check(Json.Write(Json.Read<Pack>(text)) == Json.Write(Json.Read<Pack>(Json.Write(Json.Read<Pack>(text)))), "the mod list survives writing");
        Check(Problem(() => Pack.Parse("<html>")) != null && Problem(() => Pack.Parse("{}")) != null, "a broken list is refused");
        Check(Pack.Parse(text.Replace("\"GnomeSorter\"", "\"..\\\\..\\\\x\"")).mods.All(mod => mod.id != "..\\..\\x"), "a mod with a bad id is skipped");
        Check(Versions.Compare("0.10.0", "0.9.9") > 0 && Versions.Compare("1.0", "1.0.0") == 0 && Versions.Next("0.6.9") == "0.6.10", "versions compare");

        // Finding the game
        var game = FreshGame("SteamA");
        Directory.CreateDirectory(P("SteamB", "steamapps"));
        File.WriteAllText(P("SteamB", "steamapps", "libraryfolders.vdf"), "\"libraryfolders\"\n{\n \"0\"\n {\n  \"path\"\t\t\"" + P("SteamA").Replace("\\", "\\\\") + "\"\n }\n}");
        Check(Game.Libraries(P("SteamB")).Contains(P("SteamA")), "other Steam libraries are found");
        Check(Game.RootOf(game.Win64) == game.Root && Game.RootOf(P("SteamB")) == null, "any folder inside the game will do");

        // A mod that is an early test waits until the player switches it on
        var early = pack.mods.FirstOrDefault(mod => mod.early == true);
        if (early != null)
        {
            Check(new Settings().IsOff(early), "an early test starts switched off");
            settings.SetOff(early.id, false);
            Check(!settings.IsOff(early), "and can be switched on");
        }

        // A first install
        var before = Everything(game.Root);
        var installer = new Installer(game, said.Add);
        Check(installer.Plan(pack, settings).Count == 1 + pack.mods.Count, "the plan names UE4SS and every mod");
        installer.Prepare(pack, settings).Wait();
        Check(installer.Ready && File.Exists(Path.Combine(game.Ue4ss, "UE4SS-settings.ini")), "UE4SS is in place");
        Check(pack.mods.All(mod => File.Exists(Path.Combine(game.Mods, mod.id, "Scripts", "main.lua")) && File.Exists(Path.Combine(game.Mods, mod.id, "enabled.txt"))), "every mod is in place and on");
        Check(installer.Plan(pack, settings).Count == 0, "nothing left to do");

        // On, off, without mods
        settings.SetOff("SkipShining", true);
        installer.Prepare(pack, settings).Wait();
        Check(!File.Exists(Path.Combine(game.Mods, "SkipShining", "enabled.txt")) && File.Exists(Path.Combine(game.Mods, "GnomeSorter", "enabled.txt")), "a mod can be switched off");
        settings.SetOff("SkipShining", false);
        installer.SwitchLoader(false);
        Check(!File.Exists(Path.Combine(game.Win64, "dwmapi.dll")), "playing without mods takes the loader out");
        Check(installer.Plan(pack, settings).Count == 0, "and that needs no new download");
        installer.Prepare(pack, settings).Wait();
        Check(installer.Ready && File.Exists(Path.Combine(game.Mods, "SkipShining", "enabled.txt")), "and playing with mods puts it back");
        installer.Reloading = true;
        Check(installer.Reloading, "Ctrl+R can be switched on");
        installer.Reloading = false;
        Check(!installer.Reloading, "and off");

        // Never twice
        string[] HubOff() => File.Exists(Places.HubOff) ? File.ReadAllLines(Places.HubOff) : new string[0];
        Check(HubOff().Contains("GnomeSorter"), "the Workshop copy is switched off in the Mod Hub");
        File.AppendAllText(Places.HubOff, "SomethingElse\n");
        settings.SetOff("GnomeSorter", true); installer.Prepare(pack, settings).Wait();
        Check(!HubOff().Contains("GnomeSorter") && HubOff().Contains("SomethingElse"), "it may load again when the pack's copy is off");
        settings.SetOff("GnomeSorter", false); installer.Prepare(pack, settings).Wait(); installer.Prepare(pack, settings).Wait();
        Check(HubOff().Count(line => line == "GnomeSorter") == 1, "and is off again with it");
        string second = Path.Combine(game.Mods, "GnomeSorter-old");
        Files.CopyFolder(Path.Combine(game.Mods, "GnomeSorter"), second); File.Delete(Path.Combine(second, "mod.json"));
        string listed = Path.Combine(game.Mods, "mods.txt"); File.AppendAllText(listed, "GnomeSorter-old : 1\n");
        installer.Prepare(pack, settings).Wait();
        Check(!File.Exists(Path.Combine(second, "enabled.txt")) && File.ReadAllText(listed).Contains("GnomeSorter-old : 0") && File.ReadAllText(listed).Contains("Keybinds : 1"), "a second copy under another name is switched off, nothing else");
        Check(File.Exists(Path.Combine(game.Mods, "GnomeSorter", "enabled.txt")) && File.Exists(Path.Combine(game.Mods, "SkipShining", "enabled.txt")), "the pack's own copy stays on");
        Directory.Delete(second, true);

        // Updates
        string config = Path.Combine(game.Mods, "GnomeSorter", "Scripts", "config.lua");
        File.AppendAllText(config, "-- mine");
        var info = MyMods.ReadInfo(Path.Combine(game.Mods, "GnomeSorter"));
        info.version = "0.1.0"; info.from = "pack";
        File.WriteAllText(Path.Combine(game.Mods, "GnomeSorter", "mod.json"), Json.Write(info));
        Check(installer.Plan(pack, settings).Single().StartsWith("update Gnome Sorter"), "an old version is noticed");
        installer.Prepare(pack, settings).Wait();
        Check(MyMods.ReadInfo(Path.Combine(game.Mods, "GnomeSorter")).version == pack.mods.First(mod => mod.id == "GnomeSorter").version && !File.ReadAllText(config).Contains("-- mine"), "and updated");
        Check(File.ReadAllText(Path.Combine(game.Ue4ss, "MiseryModpack-work", "old", "GnomeSorter", "Scripts", "config.lua")).Contains("-- mine"), "the version before is kept");

        // Making mods
        string mine = P("My Mods");
        foreach (var template in Template.All)
        {
            string made = MyMods.Create(mine, "Test " + template.Key + " \"é\"", "Dominik", template);
            string code = File.ReadAllText(Path.Combine(made, "Scripts", "main.lua"));
            Check(!code.Contains("{{") && MyMods.ReadInfo(made) != null, "new mod from: " + template.Title);
        }
        Check(MyMods.IdFrom("vote skip, árvíz 2!") == "VoteSkipArviz2", "names become ids");
        Check(Problem(() => MyMods.Create(mine, "!!", "", Template.All[0])) != null && Problem(() => MyMods.Create(mine, "Test menu E", "", Template.All[0])) != null, "bad and double names are refused");
        string folder = MyMods.All(mine).First(pair => pair.Value.id.StartsWith("TestMenu")).Key;
        var test = MyMods.ReadInfo(folder);
        installer.InstallTest(folder, test);
        Check(installer.Installed().Any(one => one.Info.id == test.id && one.Info.from == "test" && one.On), "test in game");
        installer.Prepare(pack, settings).Wait();
        Check(File.Exists(Path.Combine(game.Mods, test.id, "enabled.txt")), "a test mod stays on when you press Play");

        // Sharing
        string zip = MyMods.Share(mine, folder, "1.0.1", new[] { " First ", "", "Second" });
        Check(File.Exists(zip) && MyMods.ReadInfo(folder).changes[0].notes.SequenceEqual(new[] { "First", "Second" }), "share makes a file");
        string upload = MyMods.ForGitHub(mine, folder, zip, text);
        var newer = Pack.Parse(File.ReadAllText(Path.Combine(upload, "pack.json")));
        var entry = newer.mods.Single(mod => mod.id == test.id);
        Check(newer.mods.Count == pack.mods.Count + 1 && Files.Hash(Path.Combine(upload, entry.url)) == entry.sha256, "the GitHub folder has the list and the file");
        Check(newer.launcher.sha256 == pack.launcher.sha256 && newer.ue4ss.url == pack.ue4ss.url, "and the rest of the list stays");
        var other = FreshGame("Friend");
        var friend = new Installer(other, said.Add);
        friend.InstallZip(zip, null, pack);
        Check(friend.Installed().Single().Info.version == "1.0.1" && friend.Installed().Single().Info.from == "file", "a friend can add the file");
        friend.Prepare(pack, settings).Wait();
        Check(friend.Ready && friend.Installed().Count == pack.mods.Count + 1 && friend.Installed().All(one => one.On), "and Play sets up the rest around it");
        friend.RemoveMod(test.id);
        Check(friend.Installed().Count == pack.mods.Count, "a mod from a file can be removed");

        // Changing a pack mod
        var gnome = pack.mods.First(mod => mod.id == "GnomeSorter");
        string gnomeZip = Path.Combine(repo, "mods", "GnomeSorter-" + gnome.version + ".zip");
        string copy = MyMods.CopyOf(mine, gnomeZip, gnome);
        installer.InstallTest(copy, MyMods.ReadInfo(copy));
        File.WriteAllText(Path.Combine(game.Mods, "GnomeSorter", "Scripts", "mark.lua"), "");
        installer.Prepare(pack, settings).Wait();
        Check(File.Exists(Path.Combine(game.Mods, "GnomeSorter", "Scripts", "mark.lua")), "your test copy wins over the pack's version");
        Check(Problem(() => MyMods.CheckNewer("GnomeSorter", gnome.version, text)) != null && Problem(() => MyMods.CheckNewer("GnomeSorter", Versions.Next(gnome.version), text)) == null, "an update needs a higher version");
        string gnomeShared = MyMods.Share(mine, copy, Versions.Next(gnome.version), new[] { "x" });
        Check(File.ReadAllText(Path.Combine(copy, "Scripts", "version.lua")).Contains(Versions.Next(gnome.version)), "version.lua follows");
        Check(Pack.Parse(File.ReadAllText(Path.Combine(MyMods.ForGitHub(mine, copy, gnomeShared, text), "pack.json"))).mods.Count == pack.mods.Count, "an update replaces the old entry");
        installer.RemoveMod("GnomeSorter");
        installer.Prepare(pack, settings).Wait();
        Check(!File.Exists(Path.Combine(game.Mods, "GnomeSorter", "Scripts", "mark.lua")), "taking it out brings the pack's version back");

        // Bad files
        foreach (string evil in new[] { "../../../evil.txt", "..\\..\\..\\evil.txt", "/evil.txt", "C:/evil.txt" })
            Check(Problem(() => installer.InstallZip(EvilZip("evil" + Guid.NewGuid().ToString("N") + ".zip", evil), null, pack)) != null && !Directory.Exists(Path.Combine(game.Mods, "Evil")), "refused: a zip with " + evil);
        File.WriteAllText(P("broken.zip"), "not a zip");
        Check(Problem(() => installer.InstallZip(P("broken.zip"), null, pack)) != null, "refused: a damaged zip");
        Check(Problem(() => installer.InstallZip(gnomeZip, null, pack)) != null, "refused: a mod that is in the pack already");
        Check(Problem(() => Web.Download("http://example.com/x.zip", new string('a', 64), "x", said.Add).Wait()) != null, "refused: a download without https");
        Check(Problem(() => Web.Download(pack.ue4ss.url, new string('a', 64), "x", said.Add).Wait())?.Contains("damaged") == true, "refused: a download with the wrong checksum");

        // Leaving
        Directory.CreateDirectory(Path.Combine(game.Ue4ss, "cache"));
        File.WriteAllText(game.Log, "UE4SS - v4.0.0");
        Directory.CreateDirectory(Path.Combine(game.Mods, "SomeoneElse", "Scripts"));
        File.WriteAllText(Path.Combine(game.Mods, "SomeoneElse", "Scripts", "main.lua"), "");
        installer.RemoveAll(settings);
        Check(installer.Ready && File.Exists(Path.Combine(game.Mods, "SomeoneElse", "Scripts", "main.lua")) && installer.Installed().Count == 0, "someone else's mod keeps working after Remove");
        Directory.Delete(Path.Combine(game.Mods, "SomeoneElse"), true);
        installer.RemoveAll(settings);
        Check(Everything(game.Root).SequenceEqual(before), "Remove leaves the game as it was");
        Check(!HubOff().Contains("GnomeSorter") && HubOff().Contains("SomethingElse"), "and the Mod Hub's list too");

        // UE4SS that was already there
        var hub = FreshGame("Hub");
        var hubInstaller = new Installer(hub, said.Add);
        Directory.CreateDirectory(Path.Combine(hub.Mods, "MiseryModHub", "Scripts"));
        File.WriteAllText(Path.Combine(hub.Ue4ss, "UE4SS.dll"), "theirs");
        File.WriteAllText(Path.Combine(hub.Win64, "dwmapi.dll"), "theirs");
        File.WriteAllText(hub.Log, "[x] UE4SS - v4.0.0 Beta");
        hubInstaller.Prepare(pack, settings).Wait();
        Check(File.ReadAllText(Path.Combine(hub.Ue4ss, "UE4SS.dll")) == "theirs" && hubInstaller.Installed().Count == pack.mods.Count, "the Mod Hub's UE4SS is kept");
        hubInstaller.RemoveAll(settings);
        Check(File.Exists(Path.Combine(hub.Ue4ss, "UE4SS.dll")), "and stays after Remove");
        File.WriteAllText(hub.Log, "[x] UE4SS - v3.0.1");
        hubInstaller.Prepare(pack, settings).Wait();
        Check(new FileInfo(Path.Combine(hub.Ue4ss, "UE4SS.dll")).Length > 1000000 && File.ReadAllText(Path.Combine(hub.Ue4ss, "UE4SS.dll.old")) == "theirs", "an old UE4SS is updated, the old file is kept");

        // Saves
        string saves = P("SaveGames"), copies = P("copies");
        Directory.CreateDirectory(saves);
        File.WriteAllText(Path.Combine(saves, "Save1.sav"), "1");
        Installer.BackUpSaves(saves, copies, said.Add);
        Installer.BackUpSaves(saves, copies, said.Add);
        Check(Directory.GetDirectories(copies).Length == 1, "saves are copied once while nothing changes");
        for (int i = 0; i < 12; i++) Directory.CreateDirectory(Path.Combine(copies, "2020-01-" + (10 + i)));
        File.SetLastWriteTimeUtc(Path.Combine(saves, "Save1.sav"), DateTime.UtcNow.AddMinutes(1));
        System.Threading.Thread.Sleep(1100);
        Installer.BackUpSaves(saves, copies, said.Add);
        Check(Directory.GetDirectories(copies).Length == 10 && Directory.GetDirectories(copies, "2020-01-1[0-9]").Length == 0, "changed saves are copied again, ten are kept");
    }
}
