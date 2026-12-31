using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace MiseryModpack
{
    class PlayPage : Panel
    {
        readonly MainForm main;
        readonly FlowLayoutPanel list = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoScroll = true };
        readonly RichTextBox news = new RichTextBox { Dock = DockStyle.Fill, ReadOnly = true, BorderStyle = BorderStyle.None, BackColor = Theme.Back, ForeColor = Theme.Text, TabStop = false, DetectUrls = false, Cursor = Cursors.Default };
        readonly Label status = Theme.Label("", Theme.Body, Theme.Soft);
        readonly ActionButton play, plain, add, remove, update, again;
        readonly FlowLayoutPanel under = new FlowLayoutPanel { Dock = DockStyle.Bottom, AutoSize = true, Padding = new Padding(0, Theme.Px(6), 0, 0) };
        string chosen;

        public PlayPage(MainForm main)
        {
            this.main = main;
            Padding = new Padding(Theme.Px(22), Theme.Px(18), Theme.Px(22), Theme.Px(14));
            Theme.DarkScroll(list);
            Theme.DarkScroll(news);

            play = new ActionButton("PLAY", async () => await main.Play(true), ActionButton.Look.Main) { AutoSize = false, Size = new Size(Theme.Px(190), Theme.Px(56)), Margin = Padding.Empty };
            plain = new ActionButton("Play without mods", async () => await main.Play(false), ActionButton.Look.Quiet) { Margin = new Padding(0, Theme.Px(14), Theme.Px(18), 0) };
            add = new ActionButton("Add a mod from a file", AddFile, ActionButton.Look.Quiet);
            remove = new ActionButton("Remove this mod", RemoveChosen, ActionButton.Look.Quiet) { Margin = new Padding(Theme.Px(14), 0, 0, 0) };
            update = new ActionButton("Update the launcher", async () => await main.Do(() => SelfUpdate.Run(main.Pack.launcher, main.Say)));
            again = new ActionButton("Try again", async () => await main.Refresh2());
            under.Controls.AddRange(new Control[] { add, remove, update, again });

            var left = new Panel { Dock = DockStyle.Fill, Margin = new Padding(0, 0, Theme.Px(22), 0) };
            left.Controls.Add(list);
            left.Controls.Add(under);
            var right = new Panel { Dock = DockStyle.Fill, Margin = Padding.Empty };
            right.Controls.Add(news);
            var middle = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 2, RowCount = 1 };
            middle.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 60));
            middle.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 40));
            middle.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
            middle.Controls.Add(left, 0, 0);
            middle.Controls.Add(right, 1, 0);

            var bottom = new TableLayoutPanel { Dock = DockStyle.Bottom, Height = Theme.Px(78), ColumnCount = 3, RowCount = 1, Padding = new Padding(0, Theme.Px(18), 0, 0) };
            bottom.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            bottom.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            bottom.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            bottom.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
            status.AutoSize = false;
            status.AutoEllipsis = true;
            status.Dock = DockStyle.Fill;
            status.TextAlign = ContentAlignment.MiddleLeft;
            status.Margin = Padding.Empty;
            bottom.Controls.Add(status, 0, 0);
            bottom.Controls.Add(plain, 1, 0);
            bottom.Controls.Add(play, 2, 0);
            Controls.Add(middle);
            Controls.Add(bottom);
            list.ClientSizeChanged += (_, __) => FitCards();
        }

        public void Status(string text) { status.Text = text; }

        class Row { public ModInfo Mod; public InstalledMod Have; public bool Listed; }
        List<Row> Rows(List<InstalledMod> installed)
        {
            InstalledMod Have(string id) => installed.FirstOrDefault(one => one.Info.id.Equals(id, StringComparison.OrdinalIgnoreCase));
            var rows = (main.Pack?.mods ?? new List<ModInfo>()).Select(mod => new Row { Mod = mod, Have = Have(mod.id), Listed = true }).ToList();
            rows.AddRange(installed.Where(one => !rows.Any(row => row.Mod.id.Equals(one.Info.id, StringComparison.OrdinalIgnoreCase))).Select(one => new Row { Mod = one.Info, Have = one }));
            return rows;
        }

        List<Row> rows = new List<Row>();
        public void Reload()
        {
            var installer = main.Installer();
            List<InstalledMod> installed;
            try { installed = installer?.Installed() ?? new List<InstalledMod>(); } catch (IOException) { installed = new List<InstalledMod>(); }
            rows = Rows(installed);
            if (!rows.Any(row => row.Mod.id == chosen)) chosen = rows.FirstOrDefault()?.Mod.id;

            list.SuspendLayout();
            foreach (Control old in list.Controls.Cast<Control>().ToList()) { list.Controls.Remove(old); old.Dispose(); }
            foreach (var row in rows)
            {
                var (text, color) = StateOf(row);
                var mod = row.Have?.Info.from == "test" ? row.Have.Info : row.Mod;
                var card = new ModCard(mod, !main.Settings.IsOff(row.Mod), text, color, on => { main.Settings.SetOff(row.Mod.id, !on); main.Settings.Save(); BeginInvoke((Action)Reload); }, () => Choose(row.Mod.id)) { Chosen = row.Mod.id == chosen };
                card.Switch.Enabled = !main.Busy;
                list.Controls.Add(card);
            }
            if (rows.Count == 0)
            {
                var empty = Theme.Label(main.Busy ? "Getting the mod list..." : main.Problem ?? "There are no mods in the list yet.", Theme.Body, Theme.Soft);
                empty.MaximumSize = new Size(Theme.Px(420), 0);
                list.Controls.Add(empty);
            }
            list.ResumeLayout();
            FitCards();
            play.Enabled = plain.Enabled = add.Enabled = !main.Busy;
            again.Visible = !main.Busy && (main.Problem != null || main.Offline);
            update.Visible = !main.Busy && SelfUpdate.Available(main.Pack);
            ShowNews();
            if (!main.Busy) Describe();
        }

        (string, Color) StateOf(Row row)
        {
            if (row.Have?.Info.from == "test") return ("Your test copy", Theme.Yellow);
            if (row.Mod.early == true && main.Settings.IsOff(row.Mod)) return ("Early test, off", Theme.Soft);
            if (row.Have == null) return ("Not installed yet", Theme.Soft);
            if (!row.Listed) return (row.Have.Info.from == "pack" ? "No longer in the pack" : "From a file", Theme.Soft);
            if (row.Have.Info.version != row.Mod.version) return ("New version", Theme.Yellow);
            return ("Installed", Theme.Lamp);
        }

        // One line that says what Play is about to do.
        void Describe()
        {
            try
            {
                if (main.Game == null) { Status("MISERY wasn't found on this PC. Open Setup and choose the game's folder."); return; }
                if (main.Pack == null) { Status(main.Problem ?? ""); return; }
                var steps = main.Installer().Plan(main.Pack, main.Settings);
                string text = steps.Count > 0 ? "Play will " + string.Join(", ", steps) + ", then start the game." : "Everything is up to date.";
                if (main.Offline) text = "No connection, so this is the mod list from last time. " + text;
                var twice = rows.FirstOrDefault(row => row.Listed && !main.Settings.IsOff(row.Mod) && main.Game.HasWorkshopItem(row.Mod.workshop));
                if (twice != null) text = twice.Mod.Title + " is also on this PC through the Steam Workshop. Unsubscribe there, so it doesn't run twice. " + text;
                Status(text);
            }
            catch (IOException) { }
        }

        void FitCards()
        {
            int width = Math.Max(Theme.Px(260), list.ClientSize.Width - Theme.Px(4));
            foreach (var card in list.Controls.OfType<ModCard>()) card.Fit(width);
        }

        void Choose(string id)
        {
            if (chosen == id) return;
            chosen = id;
            foreach (var card in list.Controls.OfType<ModCard>()) card.Chosen = rows.Any(row => row.Mod.id == id && card.Mod.id.Equals(id, StringComparison.OrdinalIgnoreCase));
            ShowNews();
        }

        void ShowNews()
        {
            var row = rows.FirstOrDefault(one => one.Mod.id == chosen);
            remove.Visible = !main.Busy && row?.Have != null && !row.Listed;
            news.Clear();
            if (row == null) return;
            void Add(string text, Font font, Color color)
            {
                news.SelectionStart = news.TextLength;
                news.SelectionFont = font;
                news.SelectionColor = color;
                news.AppendText(text + "\n");
            }
            var mod = row.Mod;
            Add(mod.Title, Theme.Heading, Theme.Text);
            if (!string.IsNullOrEmpty(mod.who)) Add(mod.who, Theme.Body, Theme.Soft);
            if (!string.IsNullOrEmpty(mod.by)) Add("Made by " + mod.by, Theme.Body, Theme.Soft);
            foreach (var change in mod.changes ?? new List<Change>())
            {
                Add("\nNew in " + change.version, Theme.Bold, Theme.Text);
                foreach (string note in change.notes ?? new List<string>()) Add("\u2022 " + note, Theme.Body, Theme.Soft);
            }
            news.SelectionStart = 0;
            news.ScrollToCaret();
        }

        async void AddFile()
        {
            string file;
            using (var pick = new OpenFileDialog { Title = "Choose a mod file", Filter = "Mods (*.zip)|*.zip" })
            {
                if (pick.ShowDialog(main) != DialogResult.OK) return;
                file = pick.FileName;
            }
            if (!Dialog.Ask(main, "Add a mod", "A mod is a program that runs on your PC, so only add files from people you trust.\n\nAdd " + Path.GetFileName(file) + "?", "Add it")) return;
            await main.Do(async () =>
            {
                main.RequireGame();
                main.RequireClosed();
                await Task.Run(() => main.Installer().InstallZip(file, null, main.Pack));
            });
        }

        async void RemoveChosen()
        {
            var row = rows.FirstOrDefault(one => one.Mod.id == chosen);
            if (row?.Have == null || !Dialog.Ask(main, "Remove a mod", "Take " + row.Mod.Title + " out of the game?" + (row.Have.Info.from == "test" ? " Your own copy under Make mods stays." : ""), "Remove it")) return;
            await main.Do(() =>
            {
                main.RequireClosed();
                main.Installer().RemoveMod(row.Mod.id);
                return Task.CompletedTask;
            });
        }
    }
}
