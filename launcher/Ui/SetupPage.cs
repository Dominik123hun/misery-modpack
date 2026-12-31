using System;
using System.Drawing;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace MiseryModpack
{
    class SetupPage : FlowLayoutPanel
    {
        readonly MainForm main;
        readonly Label folder, status = Theme.Label("", Theme.Body, Theme.Soft), version;
        readonly ActionButton removeAll;

        public SetupPage(MainForm main)
        {
            this.main = main;
            FlowDirection = FlowDirection.TopDown;
            WrapContents = false;
            AutoScroll = true;
            Padding = new Padding(Theme.Px(22), Theme.Px(18), Theme.Px(22), Theme.Px(14));
            Theme.DarkScroll(this);

            Head("Game folder");
            folder = Line("");
            Row(new ActionButton("Choose folder", main.ChooseGame), new ActionButton("Open mods folder", () => Try(() => { main.RequireGame(); Shell.Folder(main.Game.Mods); })));
            Head("Your saves");
            Line("The launcher copies your saves before every start and keeps the last ten copies.");
            Row(new ActionButton("Open the copies", () => Try(() => Shell.Folder(Places.Backups))));
            Head("Remove everything");
            Line("Takes the mods and UE4SS out of the game folder. Your saves, and the mods you made, stay.");
            removeAll = new ActionButton("Remove all mods from the game", RemoveAll);
            Row(removeAll);
            Head("About");
            version = Line("");
            Row(new ActionButton("Look for updates", async () => await main.Refresh2()), new ActionButton("Open the GitHub page", () => Try(() => Shell.Open(Places.Repo))));
            status.MaximumSize = new Size(Theme.Px(720), 0);
            status.Margin = new Padding(0, Theme.Px(10), 0, 0);
            Controls.Add(status);
        }
        void Head(string text) { var label = Theme.Label(text, Theme.Heading); label.Margin = new Padding(0, Theme.Px(10), 0, Theme.Px(4)); Controls.Add(label); }
        Label Line(string text) { var label = Theme.Label(text, Theme.Body, Theme.Soft); label.MaximumSize = new Size(Theme.Px(720), 0); Controls.Add(label); return label; }
        void Row(params Control[] buttons)
        {
            var row = new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0, Theme.Px(4), 0, Theme.Px(8)) };
            row.Controls.AddRange(buttons);
            Controls.Add(row);
        }
        void Try(Action run) { try { run(); } catch (Exception problem) { Program.Trouble(main, problem); } }

        public void Status(string text) { if (main.Busy) status.Text = text; }
        public void Reload()
        {
            folder.Text = main.Game?.Root ?? "MISERY wasn't found on this PC. Choose the folder that Steam opens with Manage, Browse local files.";
            version.Text = "Launcher " + Program.Version + (main.Pack?.ue4ss != null ? ", UE4SS " + main.Pack.ue4ss.version : "") + (main.Problem != null ? ". " + main.Problem : main.Offline ? ". No connection right now." : "");
            removeAll.Enabled = !main.Busy && main.Game != null;
            if (!main.Busy && status.Text.EndsWith("...")) status.Text = "";
        }

        async void RemoveAll()
        {
            if (!Dialog.Ask(main, "Remove everything", "Take all mods out of the game folder? Press Play at any time to put them back.", "Remove them")) return;
            string result = null;
            await main.Do(async () =>
            {
                main.RequireGame();
                main.RequireClosed();
                result = await Task.Run(() => main.Installer().RemoveAll(main.Settings));
            });
            if (result != null) status.Text = result;
        }
    }
}
