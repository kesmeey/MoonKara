// The Windows shell opens the local MoonBit editor. Never forward arguments
// or change the user's browser profile or file associations.
using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Windows.Forms;

[assembly: System.Reflection.AssemblyTitle("MoonKara Studio")]
[assembly: System.Reflection.AssemblyProduct("MoonKara")]

internal static class Studio
{
    static string Message(string zh, string ja, string en)
    {
        switch (CultureInfo.CurrentUICulture.TwoLetterISOLanguageName)
        {
            case "zh": return zh;
            case "ja": return ja;
            default: return en;
        }
    }

    static bool Open(string file, string arguments, bool shell)
    {
        try
        {
            Process.Start(new ProcessStartInfo(file, arguments) { UseShellExecute = shell });
            return true;
        }
        catch (System.ComponentModel.Win32Exception) { return false; }
        catch (InvalidOperationException) { return false; }
    }

    [STAThread]
    static int Main(string[] args)
    {
        bool check = args.Length == 1 && args[0] == "--check";
        string page = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "app", "MoonKara.html");
        if (!File.Exists(page))
        {
            if (!check) MessageBox.Show(Message("工作台文件缺失。请先解压整个 ZIP 文件。",
                "エディターが見つかりません。ZIP をすべて展開してください。",
                "Editor missing. Extract the entire ZIP archive."), "MoonKara Studio");
            return 1;
        }

        // Encode spaces, Unicode, # and % in the absolute file URL. Only look
        // for executable files in installation directories, never beside us.
        Uri url = new Uri(page);
        if (check) return url.IsFile && url.LocalPath == page ? 0 : 2;
        foreach (string browser in new[] { @"Microsoft\Edge\Application\msedge.exe",
                                           @"Google\Chrome\Application\chrome.exe" })
        foreach (var folder in new[] { Environment.SpecialFolder.ProgramFiles,
                                        Environment.SpecialFolder.ProgramFilesX86,
                                        Environment.SpecialFolder.LocalApplicationData })
        {
            string root = Environment.GetFolderPath(folder);
            if (String.IsNullOrEmpty(root)) continue;
            string exe = Path.Combine(root, browser);
            if (File.Exists(exe) && Open(exe, "--app=\"" + url.AbsoluteUri + "\"", false)) return 0;
        }
        if (Open(page, "", true)) return 0;
        MessageBox.Show(Message("请用浏览器打开下列文件。", "ブラウザーで次のファイルを開いてください。",
            "Open this file in a browser.") + "\n" + page, "MoonKara Studio");
        return 3;
    }
}
