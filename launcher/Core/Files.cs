using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

namespace MiseryModpack
{
    static class Files
    {
        static readonly Encoding Plain = new UTF8Encoding(false);

        public static void WriteText(string path, string text)
        {
            string fresh = path + ".new";
            File.WriteAllText(fresh, text, Plain);
            if (File.Exists(path)) File.Delete(path);
            File.Move(fresh, path);
        }

        public static string Hash(string path)
        {
            using (var stream = File.OpenRead(path))
            using (var sha = SHA256.Create())
                return string.Concat(sha.ComputeHash(stream).Select(b => b.ToString("x2")));
        }

        public static void DeleteFolder(string folder)
        {
            if (!Directory.Exists(folder)) return;
            foreach (string file in Directory.GetFiles(folder, "*", SearchOption.AllDirectories)) File.SetAttributes(file, FileAttributes.Normal);
            // Explorer or an antivirus may hold a file for a moment.
            for (int attempt = 0; ; attempt++)
            {
                try { Directory.Delete(folder, true); return; }
                catch (IOException) when (attempt < 5) { Thread.Sleep(200); }
                catch (UnauthorizedAccessException) when (attempt < 5) { Thread.Sleep(200); }
            }
        }

        public static void CopyFolder(string from, string to)
        {
            Directory.CreateDirectory(to);
            foreach (string folder in Directory.GetDirectories(from, "*", SearchOption.AllDirectories)) Directory.CreateDirectory(to + folder.Substring(from.Length));
            foreach (string file in Directory.GetFiles(from, "*", SearchOption.AllDirectories)) File.Copy(file, to + file.Substring(from.Length), true);
        }

        public static void MoveFolder(string from, string to)
        {
            for (int attempt = 0; ; attempt++)
            {
                try { Directory.Move(from, to); return; }
                catch (IOException) when (attempt < 5) { Thread.Sleep(200); }
                catch (UnauthorizedAccessException) when (attempt < 5) { Thread.Sleep(200); }
            }
        }

        // Unpacks a zip into a folder. A file that tries to land outside the folder stops everything.
        public static void Unzip(string zip, string folder)
        {
            string root = Path.GetFullPath(folder).TrimEnd('\\', '/') + Path.DirectorySeparatorChar;
            long total = 0;
            using (var archive = ZipFile.OpenRead(zip))
            {
                if (archive.Entries.Count > 5000) throw new UserProblem("This zip has too many files for a mod.");
                foreach (var entry in archive.Entries)
                {
                    string name = entry.FullName.Replace('\\', '/');
                    if (name.EndsWith("/")) continue;
                    string target;
                    try { target = Path.GetFullPath(Path.Combine(root, name.Replace('/', Path.DirectorySeparatorChar))); }
                    catch (Exception problem) { throw new UserProblem("This zip has a file name that Windows can't use.", problem); }
                    if (!target.StartsWith(root, StringComparison.OrdinalIgnoreCase) || name.Contains(":")) throw new UserProblem("This zip tries to write outside its own folder, so nothing was installed.");
                    total += entry.Length;
                    if (total > 500L * 1024 * 1024) throw new UserProblem("This zip is too big for a mod.");
                    Directory.CreateDirectory(Path.GetDirectoryName(target));
                    entry.ExtractToFile(target, true);
                }
            }
        }

        // Packs a folder so that the zip holds the folder itself: Name/Scripts/main.lua
        public static void Zip(string folder, string zip)
        {
            if (File.Exists(zip)) File.Delete(zip);
            Directory.CreateDirectory(Path.GetDirectoryName(zip));
            string top = Path.GetFileName(folder.TrimEnd('\\', '/'));
            using (var archive = ZipFile.Open(zip, ZipArchiveMode.Create))
                foreach (string file in Directory.GetFiles(folder, "*", SearchOption.AllDirectories).OrderBy(name => name, StringComparer.Ordinal))
                {
                    string inside = file.Substring(folder.Length).TrimStart('\\', '/').Replace('\\', '/');
                    if (inside.StartsWith(".") || inside.Contains("/.")) continue;   // .git, .vscode
                    archive.CreateEntryFromFile(file, top + "/" + inside, CompressionLevel.Optimal);
                }
        }
    }

    static class Web
    {
        static readonly HttpClient Client = Make();
        static HttpClient Make()
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            var client = new HttpClient { Timeout = TimeSpan.FromMinutes(10) };
            client.DefaultRequestHeaders.UserAgent.ParseAdd("MiseryModpack/1.0");
            return client;
        }

        public static bool GoodHash(string hash) => hash != null && Regex.IsMatch(hash, "^[0-9a-fA-F]{64}$");

        static Uri Safe(string url)
        {
            if (!Uri.TryCreate(url, UriKind.Absolute, out Uri address) || address.Scheme != "https") throw new UserProblem("The mod list has a download address that isn't safe: " + url);
            return address;
        }

        public static async Task<string> Text(string url, string accept = null)
        {
            using (var stop = new CancellationTokenSource(TimeSpan.FromSeconds(20)))
            using (var request = new HttpRequestMessage(HttpMethod.Get, Safe(url)))
            {
                request.Headers.CacheControl = new System.Net.Http.Headers.CacheControlHeaderValue { NoCache = true };
                if (accept != null) request.Headers.Accept.ParseAdd(accept);
                using (var answer = await Client.SendAsync(request, stop.Token).ConfigureAwait(false))
                {
                    answer.EnsureSuccessStatusCode();
                    return await answer.Content.ReadAsStringAsync().ConfigureAwait(false);
                }
            }
        }

        // Downloads a file and keeps it only when its checksum is right. A good earlier download is used again.
        public static async Task<string> Download(string url, string sha256, string label, Action<string> say)
        {
            if (!GoodHash(sha256)) throw new UserProblem("The mod list has no checksum for " + label + ", so it wasn't downloaded.");
            Uri address = Safe(url);
            Directory.CreateDirectory(Places.Downloads);
            string path = Path.Combine(Places.Downloads, sha256.Substring(0, 16).ToLowerInvariant() + Path.GetExtension(address.AbsolutePath));
            if (File.Exists(path) && Files.Hash(path).Equals(sha256, StringComparison.OrdinalIgnoreCase)) return path;

            string part = path + ".part";
            try
            {
                say("Downloading " + label + "...");
                using (var answer = await Client.GetAsync(address, HttpCompletionOption.ResponseHeadersRead).ConfigureAwait(false))
                {
                    answer.EnsureSuccessStatusCode();
                    long size = answer.Content.Headers.ContentLength ?? 0, got = 0;
                    int shown = -1;
                    using (var input = await answer.Content.ReadAsStreamAsync().ConfigureAwait(false))
                    using (var output = File.Create(part))
                    {
                        var buffer = new byte[81920];
                        int read;
                        while ((read = await input.ReadAsync(buffer, 0, buffer.Length).ConfigureAwait(false)) > 0)
                        {
                            output.Write(buffer, 0, read);
                            got += read;
                            int percent = size > 0 ? (int)(got * 100 / size) : -1;
                            if (percent != shown && percent % 5 == 0) say("Downloading " + label + "... " + (shown = percent) + "%");
                        }
                    }
                }
            }
            catch (Exception problem) when (problem is HttpRequestException || problem is IOException || problem is TaskCanceledException)
            {
                throw new UserProblem("Couldn't download " + label + ". Check your internet connection and try again.", problem);
            }
            if (!Files.Hash(part).Equals(sha256, StringComparison.OrdinalIgnoreCase))
            {
                File.Delete(part);
                throw new UserProblem("The download of " + label + " came out damaged, so it wasn't installed. Try again in a few minutes.");
            }
            if (File.Exists(path)) File.Delete(path);
            File.Move(part, path);
            return path;
        }
    }
}
