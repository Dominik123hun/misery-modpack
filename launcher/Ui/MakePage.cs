using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace MiseryModpack
{
    class MakePage : Panel
    {
        readonly MainForm main;
        readonly ListBox list = new ListBox { Dock = DockStyle.Fill, BorderStyle = BorderStyle.None, BackColor = Theme.Panel, ForeColor = Theme.Text, DrawMode = DrawMode.OwnerDrawFixed, IntegralHeight = false, AccessibleName = "Your mods" };
        readonly Panel right = new Panel { Dock = DockStyle.Fill, Margin = Padding.Empty };
        readonly FlowLayoutPanel top = new FlowLayoutPanel { Dock = DockStyle.Top, FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoSize = true };
        readonly Label title = Theme.Label("", Theme.Title), state = Theme.Label("", Theme.Body, Theme.Soft), status = Theme.Label("", Theme.Body, Theme.Soft);
        readonly ActionButton test, takeOut, code, open, share, create;
        readonly FlowLayoutPanel actions = Row(), options = Row();
        readonly CheckBox everything = Check("Show the whole log"), reload = Check("Ctrl+R in the game loads changes (can crash it)");
        readonly TextBox log = new TextBox { Dock = DockStyle.Fill, Multiline = true, ReadOnly = true, WordWrap = false, ScrollBars = ScrollBars.Both, BorderStyle = BorderStyle.None, BackColor = Theme.Panel, ForeColor = Theme.Soft, Font = Theme.Code, AccessibleName = "Log" };
        readonly Timer timer = new Timer { Interval = 1000 };
        List<KeyValuePair<string, ModInfo>> mods = new List<KeyValuePair<string, ModInfo>>();
        string chosen, shownLog;
        bool filling;

        static FlowLayoutPanel Row() => new FlowLayoutPanel { AutoSize = true, WrapContents = true, Margin = new Padding(0, Theme.Px(6), 0, 0) };
        static CheckBox Check(string text) => new CheckBox { Text = text, AutoSize = true, UseMnemonic = false, ForeColor = Theme.Soft, FlatStyle = FlatStyle.Flat, Margin = new Padding(0, 0, Theme.Px(18), Theme.Px(6)) };

        public MakePage(MainForm main)
        {
            this.main = main;
            Padding = new Padding(Theme.Px(22), Theme.Px(18), Theme.Px(22), Theme.Px(14));
            Theme.DarkScroll(list);
            Theme.DarkScroll(log);
            list.ItemHeight = Theme.Px(44);
            list.DrawItem += DrawMod;
            list.SelectedIndexChanged += (_, __) => { if (!filling && list.SelectedIndex >= 0) { chosen = mods[list.SelectedIndex].Value.id; status.Text = ""; ShowMod(); } };

            create = new ActionButton("New mod", NewMod);
            var guide = new ActionButton("How to make mods", () => Try(() => Shell.Open(Places.Repo + "/blob/main/docs/making-mods.md")), ActionButton.Look.Quiet);
            var under = new FlowLayoutPanel { Dock = DockStyle.Bottom, AutoSize = true, Padding = new Padding(0, Theme.Px(10), 0, 0) };
            under.Controls.Add(create);
            under.Controls.Add(guide);
            var left = new Panel { Dock = DockStyle.Fill, Margin = new Padding(0, 0, Theme.Px(22), 0) };
            left.Controls.Add(list);
            left.Controls.Add(under);

            code = new ActionButton("Edit code", () => Try(() => Shell.Code(Chosen.Key, Path.Combine(Chosen.Key, "Scripts", "main.lua"))));
            open = new ActionButton("Open folder", () => Try(() => Shell.Folder(Chosen.Key)));
            test = new ActionButton("Test in game", Test);
            takeOut = new ActionButton("Take out of game", TakeOut);
            share = new ActionButton("Share", Share);
            actions.Controls.AddRange(new Control[] { code, open, test, takeOut, share });
            options.Controls.AddRange(new Control[] { everything, reload });
            everything.CheckedChanged += (_, __) => { shownLog = null; ShowLog(); };
            reload.CheckedChanged += (_, __) => { if (!filling) Try(() => { main.RequireGame(); main.Installer().Reloading = reload.Checked; status.Text = "This counts from the next start of the game."; }); };
            foreach (var label in new[] { title, state, status }) label.Margin = new Padding(0, 0, 0, Theme.Px(4));
            top.Controls.AddRange(new Control[] { title, state, actions, status, options });
            top.Resize += (_, __) => FitTop();
            var frame = new Panel { Dock = DockStyle.Fill, BackColor = Theme.Panel, Padding = new Padding(Theme.Px(10)) };
            frame.Controls.Add(log);
            right.Controls.Add(frame);
            right.Controls.Add(top);

            var middle = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 2, RowCount = 1 };
            middle.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, Theme.Px(290)));
            middle.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            middle.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
            middle.Controls.Add(left, 0, 0);
            middle.Controls.Add(right, 1, 0);
            Controls.Add(middle);
            timer.Tick += (_, __) => { if (Parent != null) ShowLog(); };
            timer.Start();
        }
        void FitTop()
        {
            int width = Math.Max(Theme.Px(200), right.ClientSize.Width);
            foreach (Control row in new Control[] { actions, options, title, state, status }) row.MaximumSize = new Size(width, 0);
        }

        KeyValuePair<string, ModInfo> Chosen => mods.FirstOrDefault(pair => pair.Value.id == chosen);
        void Try(Action run) { try { run(); } catch (Exception problem) { Program.Trouble(main, problem); } }
        public void Status(string text) { if (main.Busy) status.Text = text; }

        void DrawMod(object sender, DrawItemEventArgs e)
        {
            if (e.Index < 0 || e.Index >= mods.Count) return;
            bool on = (e.State & DrawItemState.Selected) != 0;
            using (var back = new SolidBrush(on ? Theme.Raised : Theme.Panel)) e.Graphics.FillRectangle(back, e.Bounds);
            if (on) using (var bar = new SolidBrush(Theme.Yellow)) e.Graphics.FillRectangle(bar, e.Bounds.X, e.Bounds.Y, Theme.Px(3), e.Bounds.Height);
            var info = mods[e.Index].Value;
            var box = new Rectangle(e.Bounds.X + Theme.Px(12), e.Bounds.Y, e.Bounds.Width - Theme.Px(70), e.Bounds.Height);
            var flags = TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine;
            TextRenderer.DrawText(e.Graphics, info.Title, Theme.Body, box, Theme.Text, flags);
            TextRenderer.DrawText(e.Graphics, info.version, Theme.Small, new Rectangle(e.Bounds.Right - Theme.Px(62), e.Bounds.Y, Theme.Px(54), e.Bounds.Height), Theme.Soft, flags | TextFormatFlags.Right);
        }

        public void Reload()
        {
            try { mods = MyMods.All(Places.MyMods); } catch (IOException) { }
            if (!mods.Any(pair => pair.Value.id == chosen)) chosen = mods.Select(pair => pair.Value.id).FirstOrDefault();
            filling = true;
            list.BeginUpdate();
            list.Items.Clear();
            foreach (var pair in mods) list.Items.Add(pair.Value.Title);
            list.SelectedIndex = mods.FindIndex(pair => pair.Value.id == chosen);
            list.EndUpdate();
            reload.Checked = main.Installer()?.Reloading ?? false;
            reload.Enabled = main.Game != null && File.Exists(Path.Combine(main.Game.Ue4ss, "UE4SS-settings.ini"));
            filling = false;
            if (!main.Busy && status.Text.EndsWith("...")) status.Text = "";
            ShowMod();
        }

        InstalledMod InGame(string id)
        {
            try { return main.Installer()?.Installed().FirstOrDefault(one => one.Info.id.Equals(id, StringComparison.OrdinalIgnoreCase) && one.Info.from == "test"); }
            catch (IOException) { return null; }
        }

        void ShowMod()
        {
            var info = Chosen.Value;
            bool any = info != null;
            foreach (Control part in new Control[] { actions, options, log.Parent }) part.Visible = any;
            create.Enabled = !main.Busy;
            if (!any)
            {
                title.Text = "Make your first mod";
                state.Text = "Press New mod, give it a name and pick what to start from. You get a small mod that already works, and then you change it.";
                return;
            }
            var inGame = InGame(info.id);
            title.Text = info.Title;
            state.Text = "Version " + info.version + (inGame != null ? ". A copy is in the game." : ". Not in the game.");
            test.Text = inGame != null ? "Test again" : "Test in game";
            takeOut.Visible = inGame != null;
            foreach (var button in new[] { test, takeOut, share }) button.Enabled = !main.Busy;
            shownLog = null;
            ShowLog();
        }

        // The end of UE4SS.log: only the lines about this mod, or all of it.
        void ShowLog()
        {
            var info = Chosen.Value;
            if (info == null || main.Game == null) { log.Text = ""; return; }
            string text;
            try
            {
                using (var stream = new FileStream(main.Game.Log, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                {
                    const int most = 400000;
                    if (stream.Length > most) stream.Seek(-most, SeekOrigin.End);
                    using (var reader = new StreamReader(stream, Encoding.UTF8)) text = reader.ReadToEnd();
                }
            }
            catch (IOException) { text = ""; }
            catch (UnauthorizedAccessException) { text = ""; }
            var lines = text.Split('\n').Select(line => line.TrimEnd('\r')).Where(line => line != "");
            if (!everything.Checked) lines = lines.Where(line => line.IndexOf(info.id, StringComparison.OrdinalIgnoreCase) >= 0);
            string result = string.Join("\r\n", lines.Skip(Math.Max(0, lines.Count() - 500)));
            if (result == "") result = "Nothing from this mod yet.\r\nPress Test in game and load your save.\r\nWhat the mod prints shows up here, and so do mistakes in its code.";
            if (result == shownLog) return;
            shownLog = result;
            log.Text = result;
            log.SelectionStart = log.TextLength;
            log.ScrollToCaret();
        }

        async void NewMod()
        {
            using (var ask = new NewModDialog(main.Settings.author, main.Pack?.mods ?? new List<ModInfo>()))
            {
                if (ask.ShowDialog(main) != DialogResult.OK) return;
                main.Settings.author = ask.Author;
                main.Settings.Save();
                string folder = null;
                await main.Do(async () =>
                {
                    if (ask.CopyOf != null)
                    {
                        string zip = await Web.Download(ask.CopyOf.url, ask.CopyOf.sha256, ask.CopyOf.Title, main.Say);
                        folder = Installer.Guard(() => MyMods.CopyOf(Places.MyMods, zip, ask.CopyOf));
                    }
                    else folder = Installer.Guard(() => MyMods.Create(Places.MyMods, ask.ModName, ask.Author, ask.Template));
                    chosen = MyMods.ReadInfo(folder).id;
                });
                status.Text = folder != null ? "Made. Press Edit code to change it, save, then press Test in game." : "";
            }
        }

        async void Test()
        {
            var (folder, info) = (Chosen.Key, Chosen.Value);
            string done = "";
            await main.Do(async () =>
            {
                main.RequireGame();
                var installer = main.Installer();
                bool running = Game.Running;
                if (running && !installer.Ready) throw new UserProblem("Mods aren't set up yet. Close MISERY, then press Test again.");
                if (!running) await Task.Run(() => installer.Prepare(main.Pack, main.Settings));
                main.Settings.SetOff(info.id, false);
                main.Settings.Save();
                await Task.Run(() => installer.InstallTest(folder, info));
                if (running) { done = installer.Reloading ? "Copied into the game. Press Ctrl+R in the game to load it." : "Copied into the game. Restart MISERY to load it."; return; }
                Game.Play();
                done = "MISERY is starting with your mod.";
                await Task.Delay(3000);
            });
            status.Text = done;
        }

        async void TakeOut()
        {
            string id = Chosen.Value.id;
            await main.Do(() =>
            {
                main.RequireClosed();
                main.Installer().RemoveMod(id);
                return Task.CompletedTask;
            });
            status.Text = "";
        }

        async void Share()
        {
            var (folder, info) = (Chosen.Key, Chosen.Value);
            var listed = main.Pack?.mods.FirstOrDefault(mod => mod.id.Equals(info.id, StringComparison.OrdinalIgnoreCase));
            string next = info.version;
            if (info.changes != null && info.changes.Any(change => change.version == next)) next = Versions.Next(next);
            if (listed != null && Versions.Compare(next, listed.version) <= 0) next = Versions.Next(listed.version);
            using (var ask = new ShareDialog(info, next, listed != null))
            {
                if (ask.ShowDialog(main) != DialogResult.OK) return;
                string zip = null, upload = null;
                bool good = await main.Do(async () =>
                {
                    string list = ask.ForPack ? await PackSource.Fresh(main.Settings) : null;
                    if (list != null) MyMods.CheckNewer(info.id, ask.ModVersion, list);
                    Installer.Guard(() =>
                    {
                        zip = MyMods.Share(Places.MyMods, folder, ask.ModVersion, ask.Notes);
                        if (list != null) upload = MyMods.ForGitHub(Places.MyMods, folder, zip, list);
                        return true;
                    });
                });
                if (!good) return;
                if (upload == null)
                {
                    Try(() => Shell.ShowFile(zip));
                    status.Text = "The file is ready: " + Path.GetFileName(zip) + ". Your friend adds it on the Play page with Add a mod from a file.";
                    return;
                }
                Try(() => { Shell.Folder(upload); Shell.Open(Places.Repo + "/upload/main"); });
                status.Text = "Drag everything in the folder that opened onto the GitHub page, then press Commit changes. Everyone gets it the next time they open the launcher.";
            }
        }

        protected override void Dispose(bool disposing) { if (disposing) timer.Dispose(); base.Dispose(disposing); }
    }

    class NewModDialog : Dialog
    {
        readonly TextBox name, author;
        readonly List<KeyValuePair<RadioButton, object>> starts = new List<KeyValuePair<RadioButton, object>>();
        public string ModName => name.Text;
        public string Author => author.Text.Trim();
        object Start => starts.First(pair => pair.Key.Checked).Value;
        public Template Template => Start as Template;
        public ModInfo CopyOf => Start as ModInfo;

        public NewModDialog(string who, List<ModInfo> packMods) : base("New mod")
        {
            name = Field("Name", "");
            Say("Start from", Theme.Bold).Margin = new Padding(0, Theme.Px(10), 0, Theme.Px(4));
            foreach (var template in Template.All) Add(template.Title, template.About, template);
            foreach (var mod in packMods) Add("A copy of " + mod.Title, "Change it, then share it as the next version.", mod);
            starts[0].Key.Checked = true;
            author = Field("Your name (shown with the mod)", who);
            var make = Answer("Make it", () =>
            {
                if (CopyOf == null && !ModInfo.GoodId.IsMatch(MyMods.IdFrom(ModName))) { Tell(this, "New mod", "Give the mod a name first. It needs at least two letters."); name.Focus(); return; }
                DialogResult = DialogResult.OK;
            });
            AcceptButton = make;
            CancelButton = Answer("Cancel", Close);
        }
        void Add(string title, string about, object value)
        {
            var pick = new RadioButton { Text = title, AutoSize = true, UseMnemonic = false, ForeColor = Theme.Text, Font = Theme.Body, FlatStyle = FlatStyle.Flat, Margin = new Padding(0, Theme.Px(2), 0, 0) };
            pick.CheckedChanged += (_, __) => { if (pick.Checked) name.Enabled = !(value is ModInfo); };
            starts.Add(new KeyValuePair<RadioButton, object>(pick, value));
            Body.Controls.Add(pick);
            var text = Say(about, Theme.Small, Theme.Soft);
            text.Margin = new Padding(Theme.Px(18), 0, 0, Theme.Px(4));
        }
    }

    class ShareDialog : Dialog
    {
        readonly TextBox version, notes;
        public bool ForPack { get; private set; }
        public string ModVersion => version.Text.Trim();
        public IEnumerable<string> Notes => notes.Text.Replace("\r", "").Split('\n');

        public ShareDialog(ModInfo mod, string next, bool inPack) : base("Share " + mod.Title)
        {
            version = Field("Version", next);
            notes = Field("What's new, one thing per line", "", 5);
            Say("For the modpack you need to be allowed to change it on GitHub. A file for a friend works for everyone.", Theme.Small, Theme.Soft).Margin = new Padding(0, Theme.Px(8), 0, 0);
            Answer(inPack ? "Update the modpack" : "Put it in the modpack", () => Finish(true));
            Answer("Make a file for a friend", () => Finish(false));
            CancelButton = Answer("Cancel", Close);
        }
        void Finish(bool forPack)
        {
            if (!ModInfo.GoodVersion.IsMatch(ModVersion)) { Tell(this, "Share", "The version has to look like 1.0.0"); version.Focus(); return; }
            if (!Notes.Any(line => line.Trim() != "")) { Tell(this, "Share", "Write at least one line about what's new."); notes.Focus(); return; }
            ForPack = forPack;
            DialogResult = DialogResult.OK;
        }
    }
}
