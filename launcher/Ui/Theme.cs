using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace MiseryModpack
{
    // Bunker colors: dark concrete, bone-white print, one warning yellow, and lamps for on and wrong.
    static class Theme
    {
        public static readonly Color Back = Color.FromArgb(0x1A, 0x1C, 0x19), Panel = Color.FromArgb(0x24, 0x27, 0x22), Raised = Color.FromArgb(0x31, 0x35, 0x2E),
            Line = Color.FromArgb(0x41, 0x46, 0x3C), Text = Color.FromArgb(0xE8, 0xE4, 0xD6), Soft = Color.FromArgb(0xAE, 0xAE, 0x9F),
            Yellow = Color.FromArgb(0xE5, 0xAE, 0x2D), YellowHot = Color.FromArgb(0xF4, 0xC4, 0x50), Ink = Color.FromArgb(0x1E, 0x1A, 0x0C),
            Lamp = Color.FromArgb(0x9C, 0xC4, 0x5F), Red = Color.FromArgb(0xE8, 0x84, 0x6A);

        static readonly float Scale;
        public static readonly Font Body, Small, Bold, Heading, Title, Play, Code;

        static Theme()
        {
            using (var screen = Graphics.FromHwnd(IntPtr.Zero)) Scale = screen.DpiX / 96f;
            string head = Has("Bahnschrift") ? "Bahnschrift" : "Segoe UI Semibold", body = "Segoe UI";
            Body = new Font(body, 9.75f);
            Small = new Font(body, 9f);
            Bold = new Font(body, 9.75f, FontStyle.Bold);
            Heading = new Font(head, 13f);
            Title = new Font(head, 17f);
            Play = new Font(head, 18f);
            Code = new Font(Has("Consolas") ? "Consolas" : FontFamily.GenericMonospace.Name, 9f);
        }
        static bool Has(string name) => FontFamily.Families.Any(family => family.Name == name);
        public static int Px(int size) => (int)Math.Round(size * Scale);

        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr window, int what, ref int value, int size);
        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] static extern int SetWindowTheme(IntPtr window, string app, string list);
        public static void DarkFrame(Form form)
        {
            form.HandleCreated += (_, __) => { try { int on = 1; DwmSetWindowAttribute(form.Handle, 20, ref on, 4); } catch { } };
        }
        public static void DarkScroll(Control control)
        {
            control.HandleCreated += (_, __) => { try { SetWindowTheme(control.Handle, "DarkMode_Explorer", null); } catch { } };
        }

        public static GraphicsPath Round(Rectangle box, int radius)
        {
            var path = new GraphicsPath();
            int d = radius * 2;
            path.AddArc(box.X, box.Y, d, d, 180, 90);
            path.AddArc(box.Right - d, box.Y, d, d, 270, 90);
            path.AddArc(box.Right - d, box.Bottom - d, d, d, 0, 90);
            path.AddArc(box.X, box.Bottom - d, d, d, 90, 90);
            path.CloseFigure();
            return path;
        }

        public static Label Label(string text, Font font = null, Color? color = null) => new Label
        {
            Text = text, Font = font ?? Body, ForeColor = color ?? Text, AutoSize = true, UseMnemonic = false, Margin = new Padding(0, 0, 0, Px(6)), BackColor = Color.Transparent,
        };
    }

    // The three weights of button: Main (yellow, one per screen), Normal, and Quiet (looks like a link).
    class ActionButton : Button
    {
        public enum Look { Normal, Main, Quiet, Tab }
        readonly Look look;
        bool chosen;
        public bool Chosen { get => chosen; set { chosen = value; Paint2(); } }

        public ActionButton(string text, Action run, Look look = Look.Normal)
        {
            this.look = look;
            Text = text;
            UseMnemonic = false;
            FlatStyle = FlatStyle.Flat;
            Cursor = Cursors.Hand;
            AutoSize = true;
            AutoSizeMode = AutoSizeMode.GrowAndShrink;
            Font = look == Look.Main ? Theme.Play : look == Look.Tab ? Theme.Heading : Theme.Body;
            Padding = look == Look.Quiet ? new Padding(0, Theme.Px(3), 0, Theme.Px(3)) : new Padding(Theme.Px(10), Theme.Px(4), Theme.Px(10), Theme.Px(4));
            Margin = new Padding(0, 0, Theme.Px(8), Theme.Px(8));
            FlatAppearance.BorderSize = look == Look.Normal ? 1 : 0;
            FlatAppearance.BorderColor = Theme.Line;
            Click += (_, __) => run();
            EnabledChanged += (_, __) => Paint2();
            Paint2();
        }
        void Paint2()
        {
            bool main = look == Look.Main && Enabled;
            BackColor = main ? Theme.Yellow : look == Look.Quiet || look == Look.Tab ? Theme.Back : Theme.Raised;
            ForeColor = main ? Theme.Ink : !Enabled ? Theme.Soft : look == Look.Quiet ? Theme.Yellow : look == Look.Tab ? (chosen ? Theme.Yellow : Theme.Soft) : Theme.Text;
            FlatAppearance.MouseOverBackColor = main ? Theme.YellowHot : look == Look.Quiet || look == Look.Tab ? Theme.Panel : Theme.Line;
            FlatAppearance.MouseDownBackColor = main ? Theme.Yellow : Theme.Panel;
            Invalidate();
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            if (look == Look.Tab && chosen)
                using (var brush = new SolidBrush(Theme.Yellow)) e.Graphics.FillRectangle(brush, Theme.Px(10), Height - Theme.Px(3), Width - Theme.Px(20), Theme.Px(3));
            if (Focused && ShowFocusCues)
                using (var pen = new Pen(look == Look.Main ? Theme.Ink : Theme.Yellow)) e.Graphics.DrawRectangle(pen, 2, 2, Width - 5, Height - 5);
        }
    }

    // A breaker switch with a lamp: the lamp is lit when the mod is on.
    class Breaker : CheckBox
    {
        public Breaker()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
            AutoSize = false;
            Size = new Size(Theme.Px(46), Theme.Px(24));
            Cursor = Cursors.Hand;
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Parent?.BackColor ?? Theme.Panel);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            var box = new Rectangle(1, 1, Width - 3, Height - 3);
            using (var path = Theme.Round(box, box.Height / 2))
            using (var fill = new SolidBrush(Checked ? Color.FromArgb(0x3E, 0x4C, 0x2B) : Theme.Back))
            using (var edge = new Pen(Focused ? Theme.Yellow : Checked ? Theme.Lamp : Theme.Line))
            {
                g.FillPath(fill, path);
                g.DrawPath(edge, path);
            }
            int size = box.Height - Theme.Px(8), top = box.Y + Theme.Px(4);
            using (var knob = new SolidBrush(Checked ? Theme.Lamp : Theme.Soft))
                g.FillEllipse(knob, Checked ? box.Right - size - Theme.Px(4) : box.X + Theme.Px(4), top, size, size);
        }
    }

    // One mod in the list on the Play page.
    class ModCard : Panel
    {
        public readonly ModInfo Mod;
        public readonly Breaker Switch;
        readonly string state;
        readonly Color stateColor;
        bool chosen;
        public bool Chosen { get => chosen; set { chosen = value; Invalidate(); } }

        public ModCard(ModInfo mod, bool on, string state, Color stateColor, Action<bool> switched, Action select)
        {
            Mod = mod;
            this.state = state;
            this.stateColor = stateColor;
            DoubleBuffered = true;
            ResizeRedraw = true;
            BackColor = Theme.Panel;
            Cursor = Cursors.Hand;
            TabStop = false;
            Margin = new Padding(0, 0, 0, Theme.Px(8));
            Switch = new Breaker { Checked = on, AccessibleName = mod.Title + ", on or off", Location = new Point(Theme.Px(14), Theme.Px(16)) };
            Switch.CheckedChanged += (_, __) => { switched(Switch.Checked); Invalidate(); };
            Switch.Enter += (_, __) => select();
            Controls.Add(Switch);
            Click += (_, __) => select();
        }

        int TextLeft => Theme.Px(74);
        const TextFormatFlags Wrap = TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix, One = TextFormatFlags.NoPrefix | TextFormatFlags.EndEllipsis | TextFormatFlags.SingleLine;
        public void Fit(int width)
        {
            Width = width;
            int text = TextRenderer.MeasureText(Mod.description ?? "", Theme.Body, new Size(width - TextLeft - Theme.Px(14), 1000), Wrap).Height;
            Height = Theme.Px(36) + text + Theme.Px(12);
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            int right = Width - Theme.Px(14), top = Theme.Px(9);
            bool on = Switch.Checked;
            Size about = TextRenderer.MeasureText(g, state, Theme.Small, Size, One);
            TextRenderer.DrawText(g, state, Theme.Small, new Point(right - about.Width, top + Theme.Px(4)), on ? stateColor : Theme.Soft, One);
            Size name = TextRenderer.MeasureText(g, Mod.Title, Theme.Heading, Size, One);
            int room = Math.Min(name.Width, right - about.Width - TextLeft - Theme.Px(60));
            TextRenderer.DrawText(g, Mod.Title, Theme.Heading, new Rectangle(TextLeft, top, room, name.Height), on ? Theme.Text : Theme.Soft, One);
            TextRenderer.DrawText(g, Mod.version, Theme.Small, new Point(TextLeft + room + Theme.Px(4), top + Theme.Px(4)), Theme.Soft, One);
            TextRenderer.DrawText(g, Mod.description ?? "", Theme.Body, new Rectangle(TextLeft, Theme.Px(36), right - TextLeft, Height), Theme.Soft, Wrap);
            using (var pen = new Pen(chosen ? Theme.Yellow : Theme.Line)) g.DrawRectangle(pen, 0, 0, Width - 1, Height - 1);
        }
    }

    // A dark window for questions, with the answer buttons at the bottom.
    class Dialog : Form
    {
        protected readonly FlowLayoutPanel Body, Buttons;
        protected int Wide => Theme.Px(460);
        public Dialog(string title)
        {
            Text = title;
            Font = Theme.Body;
            BackColor = Theme.Back;
            ForeColor = Theme.Text;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = MinimizeBox = ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            AutoSize = true;
            AutoSizeMode = AutoSizeMode.GrowAndShrink;
            Theme.DarkFrame(this);
            var all = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = false, Padding = new Padding(Theme.Px(20), Theme.Px(16), Theme.Px(20), Theme.Px(10)) };
            Body = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = false, Margin = Padding.Empty };
            Buttons = new FlowLayoutPanel { AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, WrapContents = false, Margin = new Padding(0, Theme.Px(12), 0, 0) };
            all.Controls.Add(Body);
            all.Controls.Add(Buttons);
            Controls.Add(all);
        }
        protected Label Say(string text, Font font = null, Color? color = null)
        {
            var label = Theme.Label(text, font, color);
            label.MaximumSize = new Size(Wide, 0);
            Body.Controls.Add(label);
            return label;
        }
        protected TextBox Field(string caption, string value, int lines = 1)
        {
            var label = Say(caption, Theme.Bold);
            label.Margin = new Padding(0, Theme.Px(10), 0, Theme.Px(4));
            var box = new TextBox { Text = value ?? "", Width = Wide, BackColor = Theme.Panel, ForeColor = Theme.Text, BorderStyle = BorderStyle.FixedSingle, Font = Theme.Body, AccessibleName = caption, Margin = new Padding(0, 0, 0, Theme.Px(4)) };
            if (lines > 1) { box.Multiline = true; box.AcceptsReturn = true; box.Height = Theme.Px(20) * lines; box.ScrollBars = ScrollBars.Vertical; }
            Body.Controls.Add(box);
            return box;
        }
        protected ActionButton Answer(string text, Action run)
        {
            var button = new ActionButton(text, run);
            Buttons.Controls.Add(button);
            return button;
        }

        public static void Tell(IWin32Window owner, string title, string text)
        {
            using (var box = new Dialog(title))
            {
                box.Say(text);
                box.AcceptButton = box.CancelButton = box.Answer("OK", box.Close);
                box.ShowDialog(owner);
            }
        }
        public static bool Ask(IWin32Window owner, string title, string text, string yes)
        {
            using (var box = new Dialog(title))
            {
                box.Say(text);
                box.Answer(yes, () => box.DialogResult = DialogResult.Yes);
                box.CancelButton = box.Answer("Cancel", box.Close);
                return box.ShowDialog(owner) == DialogResult.Yes;
            }
        }
    }
}
