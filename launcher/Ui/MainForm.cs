using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace MiseryModpack
{
    // The window: the tabs on top and one page below them. It also holds what the pages share.
    class MainForm : Form
    {
        public Settings Settings = Settings.Load();
        public Game Game;
        public Pack Pack;
        public bool Offline, Busy;
        public string Problem;   // why there is no mod list

        readonly Panel stage = new Panel { Dock = DockStyle.Fill };
        readonly List<ActionButton> tabs = new List<ActionButton>();
        readonly PlayPage play;
        readonly MakePage make;
        readonly SetupPage setup;
        Control shown;

        public MainForm()
        {
            Text = "MISERY Modpack";
            Font = Theme.Body;
            BackColor = Theme.Back;
            ForeColor = Theme.Text;
            ClientSize = new Size(Theme.Px(1000), Theme.Px(660));
            MinimumSize = new Size(Theme.Px(860), Theme.Px(560));
            StartPosition = FormStartPosition.CenterScreen;
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
            Theme.DarkFrame(this);

            string folder = Game.RootOf(Settings.game) ?? Game.Find();
            if (folder != null) Game = new Game(folder);

            play = new PlayPage(this) { Dock = DockStyle.Fill };
            make = new MakePage(this) { Dock = DockStyle.Fill };
            setup = new SetupPage(this) { Dock = DockStyle.Fill };

            var head = new Panel { Dock = DockStyle.Top, Height = Theme.Px(62) };
head.Controls.Add(new Panel { Dock = DockStyle.Bottom, Height = 1, BackColor = Theme.Line });
            var title = Theme.Label("MISERY Modpack", Theme.Title);
            title.Location = new Point(Theme.Px(22), Theme.Px(15));
            head.Controls.Add(title);
            var row = new FlowLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = false, Location = new Point(Theme.Px(270), Theme.Px(14)) };
            head.Resize += (_, __) => row.Left = Math.Max(title.Right + Theme.Px(30), Theme.Px(250));
            foreach (var (text, page) in new (string, Control)[] { ("Play", play), ("Make mods", make), ("Setup", setup) })
            {
                ActionButton tab = null;
                tab = new ActionButton(text, () => Show(page, tab), ActionButton.Look.Tab) { Margin = Padding.Empty };
                tabs.Add(tab);
                row.Controls.Add(tab);
            }
            head.Controls.Add(row);
            Controls.Add(stage);
            Controls.Add(head);
            Show(play, tabs[0]);
            Shown += async (_, __) => { await Refresh2(); await UpdateMyself(); };
            Activated += (_, __) => { if (!Busy && shown == make) make.Reload(); };
        }

        void Show(Control page, ActionButton tab)
        {
            foreach (var other in tabs) other.Chosen = other == tab;
            shown = page;
            stage.SuspendLayout();
            stage.Controls.Clear();
            stage.Controls.Add(page);
            stage.ResumeLayout();
            Redraw();
        }
        public void Redraw()
        {
            if (shown == play) play.Reload();
            else if (shown == make) make.Reload();
            else setup.Reload();
        }

        public Installer Installer(Action<string> say = null) => Game == null ? null : new Installer(Game, say ?? Say);

        // Progress texts come from background work, so they hop over to the window first.
        public void Say(string text)
        {
            if (IsDisposed || !IsHandleCreated) return;
            BeginInvoke((Action)(() => { play.Status(text); make.Status(text); setup.Status(text); }));
        }

        // Runs one job at a time and shows its problem, if any.
        public async Task<bool> Do(Func<Task> work)
        {
            if (Busy) return false;
            Busy = true;
            UseWaitCursor = true;
            Redraw();
            bool good = false;
            try { await work(); good = true; }
            catch (Exception problem) { Program.Trouble(this, problem); }
            finally
            {
                Busy = false;
                UseWaitCursor = false;
                if (!IsDisposed) Redraw();
            }
            return good;
        }

        public Task Refresh2() => Do(GetList);
        async Task GetList()
        {
            Say("Looking for new versions...");
            try { (Pack, Offline) = await Task.Run(() => PackSource.Get(Settings)); Problem = null; }
            catch (UserProblem problem) { Problem = problem.Message; }
        }

        // A new launcher installs itself at the start. When that fails, the button on the Play page stays as the way to do it.
        async Task UpdateMyself()
        {
            if (Busy || IsDisposed || !SelfUpdate.Due(Pack, Settings)) return;
            Busy = true;
            Redraw();
            try { await SelfUpdate.Run(Pack.launcher, Settings, Say); }
            catch (Exception) { }
            finally
            {
                Busy = false;
                if (!IsDisposed) Redraw();
            }
        }

        public void RequireGame()
        {
            if (Game == null || !Game.IsGame(Game.Root)) throw new UserProblem("The launcher doesn't know where MISERY is installed. Open Setup and choose the game's folder.");
        }
        public void RequireClosed()
        {
            if (Game.Running) throw new UserProblem("MISERY is running. Close the game first, then try again.");
        }

        public void ChooseGame()
        {
            using (var pick = new FolderBrowserDialog { Description = "Choose the MISERY folder. In Steam: right-click MISERY, Manage, Browse local files.", ShowNewFolderButton = false, SelectedPath = Game?.Root ?? "" })
            {
                if (pick.ShowDialog(this) != DialogResult.OK) return;
                string root = Game.RootOf(pick.SelectedPath);
                if (root == null) { Dialog.Tell(this, "MISERY Modpack", "MISERY isn't in that folder. In Steam, right-click MISERY, then Manage, then Browse local files. That is the folder to choose."); return; }
                Game = new Game(root);
                Settings.game = root;
                Settings.Save();
                Redraw();
            }
        }

        // Sets everything up and starts the game.
        public Task Play(bool withMods) => Do(async () =>
        {
            RequireGame();
            if (Game.Running) throw new UserProblem("MISERY is already running.");
            var installer = Installer();
            if (withMods) await GetList();   // the launcher may have been open for hours
            await Task.Run(() => MiseryModpack.Installer.BackUpSaves(Places.Saves, Places.Backups, Say));
            if (withMods) await Task.Run(() => installer.Prepare(Pack, Settings));
            else MiseryModpack.Installer.Guard(() => { installer.SwitchLoader(false); return true; });
            Say("Starting MISERY...");
            Game.Play();
            await Task.Delay(4000);
        });
    }
}
