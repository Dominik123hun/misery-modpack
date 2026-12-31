using System;
using System.IO;
using System.Net.Http;
using System.Threading.Tasks;

namespace MiseryModpack
{
    // The list of mods on GitHub, with the last good copy as a fallback for playing offline.
    static class PackSource
    {
        public static async Task<(Pack pack, bool offline)> Get(Settings settings)
        {
            string url = string.IsNullOrWhiteSpace(settings.packUrl) ? Places.PackUrl : settings.packUrl;
            try
            {
                string text = await Web.Text(url).ConfigureAwait(false);
                var pack = Resolve(Pack.Parse(text), url);
                Directory.CreateDirectory(Places.Data);
                Files.WriteText(Places.PackCache, text);
                return (pack, false);
            }
            catch (Exception problem) when (problem is HttpRequestException || problem is TaskCanceledException || problem is OperationCanceledException || problem is IOException)
            {
                if (!File.Exists(Places.PackCache)) throw new UserProblem("The mod list couldn't be downloaded. Check your internet connection, then press Try again.", problem);
                return (Resolve(Pack.Parse(File.ReadAllText(Places.PackCache)), url), true);
            }
        }

        // Straight from the repository: the normal address can be a few minutes behind.
        public static async Task<string> Fresh(Settings settings)
        {
            if (!string.IsNullOrWhiteSpace(settings.packUrl)) return await Web.Text(settings.packUrl).ConfigureAwait(false);
            try { return await Web.Text(Places.FreshPackUrl, "application/vnd.github.raw+json").ConfigureAwait(false); }
            catch (HttpRequestException) { return await Web.Text(Places.PackUrl).ConfigureAwait(false); }
        }

        static Pack Resolve(Pack pack, string url)
        {
            var here = new Uri(url);
            foreach (var mod in pack.mods) mod.url = new Uri(here, mod.url).AbsoluteUri;
            if (pack.launcher?.url != null) pack.launcher.url = new Uri(here, pack.launcher.url).AbsoluteUri;
            return pack;
        }
    }
}
