using System;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace MiseryModpack
{
    static class Program
    {
        public static string Version => Assembly.GetExecutingAssembly().GetName().Version.ToString(3);

        [STAThread]
        static void Main()
        {
            using (var only = new Mutex(true, "MiseryModpackLauncher", out bool first))
            {
                // Waits a moment for the other one to close, because an update restarts the launcher.
                try { if (!first && !only.WaitOne(3000)) return; } catch (AbandonedMutexException) { }
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                Application.ThreadException += (_, e) => Trouble(null, e.Exception);
                SelfUpdate.CleanUp();
                Application.Run(new MainForm());
                only.ReleaseMutex();
            }
        }

        // Shows what went wrong. Anything unexpected also goes to a file that can be sent along.
        public static void Trouble(IWin32Window owner, Exception problem)
        {
            if (problem is AggregateException many && many.InnerException != null) problem = many.InnerException;
            if (problem is UserProblem) { Dialog.Tell(owner, "MISERY Modpack", problem.Message); return; }
            string file = Path.Combine(Places.Data, "launcher-error.txt");
            try { Directory.CreateDirectory(Places.Data); File.WriteAllText(file, "MISERY Modpack " + Version + "\r\n" + problem); } catch { }
            Dialog.Tell(owner, "MISERY Modpack", "Something went wrong: " + problem.Message + "\n\nThe details are in " + file);
        }
    }

    // Replaces the running launcher with the one from the mod list.
    static class SelfUpdate
    {
        static string Me => Assembly.GetExecutingAssembly().Location;
        public static bool Available(Pack pack) => pack?.launcher?.url != null && Web.GoodHash(pack.launcher.sha256) && Versions.Compare(pack.launcher.version, Program.Version) > 0;

        // By itself at the start. Each file is tried once, so a faulty one can't restart the launcher forever.
        public static bool Due(Pack pack, Settings settings) => Available(pack) && !pack.launcher.sha256.Equals(settings.updatedTo, StringComparison.OrdinalIgnoreCase);

        public static async Task Run(FileRef fresh, Settings settings, Action<string> say)
        {
            string file = await Web.Download(fresh.url, fresh.sha256, "launcher " + fresh.version, say);
            string old = Me + ".old";
            Installer.Guard(() =>
            {
                if (File.Exists(old)) File.Delete(old);
                File.Move(Me, old);   // Windows lets a running program be renamed, but not overwritten
                try { File.Copy(file, Me); }
                catch { if (File.Exists(Me)) File.Delete(Me); File.Move(old, Me); throw; }
                return true;
            });
            settings.updatedTo = fresh.sha256;
            settings.Save();
            say("Starting the new launcher...");
            Shell.Open(Me);
            Application.Exit();
        }
        public static void CleanUp() { try { File.Delete(Me + ".old"); } catch { } }
    }
}
