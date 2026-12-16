using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace OpenTuneWebView2Login
{
    static class Program
    {
        private const string StartUrl = "https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fmusic.youtube.com%2F";
        private const string TargetUrl = "https://music.youtube.com/";

        [STAThread]
        static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            string profileDir = args.Length > 0 && !string.IsNullOrWhiteSpace(args[0])
                ? args[0]
                : Path.Combine(Path.GetTempPath(), "opentune-wv2-" + Guid.NewGuid().ToString("N"));

            try
            {
                Directory.CreateDirectory(profileDir);
                var form = new LoginForm(profileDir);
                Application.Run(form);
                if (!string.IsNullOrEmpty(form.ResultCookie))
                {
                    Console.WriteLine("cookie " + form.ResultCookie);
                }
                else if (!string.IsNullOrEmpty(form.ErrorMessage))
                {
                    Console.WriteLine("failed " + form.ErrorMessage.Replace('\n', ' ').Replace('\r', ' '));
                    Environment.ExitCode = 1;
                }
                else
                {
                    Console.WriteLine("cancelled");
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine("failed " + ex.Message.Replace('\n', ' ').Replace('\r', ' '));
                Environment.ExitCode = 1;
            }
        }
    }

    class LoginForm : Form
    {
        private readonly string _profileDir;
        private readonly WebView2 _webView;
        private readonly Timer _pollTimer;
        private bool _resolved = false;

        public string ResultCookie { get; private set; }
        public string ErrorMessage { get; private set; }

        public LoginForm(string profileDir)
        {
            _profileDir = profileDir;
            Text = "YouTube Music - Sign In";
            Size = new Size(520, 740);
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(18, 18, 22);

            _webView = new WebView2
            {
                Dock = DockStyle.Fill
            };
            Controls.Add(_webView);

            _pollTimer = new Timer { Interval = 1200 };
            _pollTimer.Tick += async (s, e) => await CheckCookiesAsync();

            Load += async (s, e) => await InitAsync();
            FormClosing += (s, e) => _pollTimer.Stop();
        }

        private async Task InitAsync()
        {
            try
            {
                var options = new CoreWebView2EnvironmentOptions(
                    "--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection,DeviceBoundSessions,EnableBoundSessionCredentials"
                );
                var env = await CoreWebView2Environment.CreateAsync(null, _profileDir, options);
                await _webView.EnsureCoreWebView2Async(env);
                _webView.CoreWebView2.NavigationCompleted += async (s, e) => await CheckCookiesAsync();
                _webView.CoreWebView2.Navigate("https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fmusic.youtube.com%2F");
                _pollTimer.Start();
            }
            catch (Exception ex)
            {
                ErrorMessage = ex.Message;
                Close();
            }
        }

        private async Task CheckCookiesAsync()
        {
            if (_resolved || _webView.CoreWebView2 == null) return;
            try
            {
                string src = _webView.CoreWebView2.Source ?? "";
                if (!src.StartsWith("https://music.youtube.com", StringComparison.OrdinalIgnoreCase) &&
                    !src.StartsWith("https://www.youtube.com", StringComparison.OrdinalIgnoreCase))
                {
                    return;
                }

                var cookies = await _webView.CoreWebView2.CookieManager.GetCookiesAsync("https://music.youtube.com/");
                if (cookies == null || cookies.Count == 0) return;

                bool hasSapisid = cookies.Any(c =>
                    (c.Name == "SAPISID" || c.Name == "__Secure-3PAPISID" || c.Name == "__Secure-1PAPISID") &&
                    !string.IsNullOrWhiteSpace(c.Value));

                if (!hasSapisid) return;

                var pairs = new List<string>();
                var seen = new HashSet<string>(StringComparer.Ordinal);
                foreach (var c in cookies)
                {
                    if (!string.IsNullOrWhiteSpace(c.Name) && seen.Add(c.Name))
                    {
                        pairs.Add(c.Name + "=" + c.Value);
                    }
                }

                _resolved = true;
                _pollTimer.Stop();
                ResultCookie = string.Join("; ", pairs);
                Close();
            }
            catch
            {
                // Ignore transient errors while navigating
            }
        }
    }
}
