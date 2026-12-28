// Windows file-picker shell. All analysis, naming and media operations live in the MoonBit CLI.
using System;
using System.IO;
using System.Text;
using System.Linq;
using System.Drawing;
using System.Diagnostics;
using System.Globalization;
using System.Windows.Forms;
using System.Collections.Generic;
using System.Threading.Tasks;

[assembly: System.Reflection.AssemblyTitle("MoonKara Export")]
[assembly: System.Reflection.AssemblyProduct("MoonKara")]

internal sealed class ExportWindow : Form
{
    static readonly string Cli = Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"cli","MoonKara.exe");
    static readonly string[] Codes = {"zh","ja","en"};
    readonly ComboBox language = new ComboBox {DropDownStyle=ComboBoxStyle.DropDownList, Width=128};
    readonly TextBox[] entries = new TextBox[7];
    readonly List<Action> labels = new List<Action>();
    readonly TableLayoutPanel files = new TableLayoutPanel {Dock=DockStyle.Fill,ColumnCount=3,RowCount=7};
    readonly FlowLayoutPanel commands = new FlowLayoutPanel {Dock=DockStyle.Fill,WrapContents=false};
    readonly CheckBox clean = new CheckBox {AutoSize=true};
    readonly CheckBox alpha = new CheckBox {AutoSize=true};
    readonly TextBox result = new TextBox {Dock=DockStyle.Fill,ReadOnly=true,Multiline=true,ScrollBars=ScrollBars.Vertical,BackColor=Color.FromArgb(246,246,252),BorderStyle=BorderStyle.FixedSingle};
    bool busy;
    string T(string zh,string ja,string en) {return new[]{zh,ja,en}[language.SelectedIndex];}
    void Localize(Control c,string zh,string ja,string en) {labels.Add(()=>c.Text=T(zh,ja,en));}
    string Field(int index) {return entries[index].Text.Trim().Trim('"');}
    void Pick(int i)
    {
        if(i==4||i==5) {
            using(var dialog=new FolderBrowserDialog()) {
                dialog.Description=i==5?T("选择输出的上级目录","保存先の親フォルダー","Choose a parent folder"):T("选择字体目录","フォントフォルダー","Choose a font folder");
                if(dialog.ShowDialog(this)!=DialogResult.OK) return;
                entries[i].Text=i==5?Path.Combine(dialog.SelectedPath,"MoonKara-export"):dialog.SelectedPath;
            }
        } else {
            using(var dialog=new OpenFileDialog()) {
                dialog.Filter=i==0?"MoonKara|*.moonkara.json;*.json":i==6?"FFmpeg|ffmpeg.exe":"Media|*.wav;*.mp4;*.mov;*.mkv;*.avi;*.flac;*.ogg;*.aac;*.mp3;*.webm;*.m4a|*.*|*.*";
                if(dialog.ShowDialog(this)!=DialogResult.OK) return;
                entries[i].Text=dialog.FileName;
                if(i==0&&Field(5)=="") entries[5].Text=Path.Combine(Path.GetDirectoryName(dialog.FileName),"MoonKara-export");
            }
        }
    }
    void AddField(int i,string zh,string ja,string en)
    {
        var label=new Label {Dock=DockStyle.Fill,TextAlign=ContentAlignment.MiddleLeft};
        Localize(label,zh,ja,en);
        var box=entries[i]=new TextBox {Dock=DockStyle.Fill,AllowDrop=true};
        box.DragEnter+=(s,e)=>e.Effect=e.Data.GetDataPresent(DataFormats.FileDrop)?DragDropEffects.Copy:DragDropEffects.None;
        box.DragDrop+=(s,e)=>{var items=e.Data.GetData(DataFormats.FileDrop) as string[]; if(items!=null&&items.Length==1)box.Text=items[0];};
        var choose=new Button {Dock=DockStyle.Fill,Text="…",UseVisualStyleBackColor=true};
        choose.Click+=(s,e)=>Pick(i);
        files.RowStyles.Add(new RowStyle(SizeType.Percent,100f/7));
        files.Controls.Add(label,0,i);files.Controls.Add(box,1,i);files.Controls.Add(choose,2,i);
    }
    void AddCommand(string command,string zh,string ja,string en)
    {
        var button=new Button {AutoSize=true,Height=35,MinimumSize=new Size(98,32),Padding=new Padding(5,1,5,1)};
        if(command=="deliver") {button.BackColor=Color.FromArgb(94,65,194);button.ForeColor=Color.White;button.FlatStyle=FlatStyle.Flat;}
        Localize(button,zh,ja,en);
        button.Click+=async (s,e)=>await Execute(command);
        commands.Controls.Add(button);
    }
    string Required(int index)
    {
        var text=Field(index);
        if(text.Length==0) {entries[index].Focus(); throw new ArgumentException(T("请补全选中的路径。","選択したパスを入力してください。","Fill in the selected field."));}
        var path=Path.GetFullPath(text);
        if(index!=5 && !(index==4?Directory.Exists(path):File.Exists(path))) throw new FileNotFoundException(path);
        return path;
    }
    static string Quote(string arg)
    {
        if(arg.IndexOfAny(new[]{'"','\n','\r','\0'})>=0)throw new ArgumentException("Invalid path");
        return "\""+arg+new string('\\',arg.Length-arg.TrimEnd('\\').Length)+"\"";
    }
    async Task Execute(string command)
    {
        if(busy)return;
        try {
            var args=new List<string>{"--lang",Codes[language.SelectedIndex],command};
            if(command=="sync"){args.Add(Required(1));args.Add(Required(2));}
            else {
                args.Add(Required(0));
                if(command=="deliver"){
                    args.Add(Required(1));args.Add(Required(5));
                    if(Field(2)!=""){args.Add("--backing");args.Add(Required(2));}
                    if(Field(3)!=""){
                        if(Field(2)=="")throw new ArgumentException(T("混合和声还需要伴奏。","コーラスには伴奏が必要です。","Harmony also requires backing audio."));
                        args.Add("--harmony");args.Add(Required(3));
                    }
                    if(alpha.Checked)args.Add("--alpha");
                    if(clean.Checked)args.Add("--clean");
                }
                if(Field(4)!=""){args.Add("--fonts");args.Add(Required(4));}
            }
            var start=new ProcessStartInfo(Cli,String.Join(" ",args.Select(Quote))) {
                CreateNoWindow=true,UseShellExecute=false,RedirectStandardOutput=true,RedirectStandardError=true,
                StandardOutputEncoding=Encoding.UTF8,StandardErrorEncoding=Encoding.UTF8
            };
            if(Field(6)!="") {
                string ff=Required(6);
                if(!Path.GetFileName(ff).Equals("ffmpeg.exe",StringComparison.OrdinalIgnoreCase))throw new ArgumentException("Select ffmpeg.exe");
                start.EnvironmentVariables["MOONKARA_FFMPEG"]=ff;
            }
            busy=true;
            commands.Enabled=files.Enabled=language.Enabled=false;
            result.Text=T("正在本机处理，请稍候…","処理中です…","Processing locally…");
            using(var process=Process.Start(start)) {
                var output=process.StandardOutput.ReadToEndAsync();
                var error=process.StandardError.ReadToEndAsync();
                await Task.Run(()=>process.WaitForExit());
                result.Text=((await output)+"\n"+(await error)).Trim().Replace("\r","").Replace("\n","\r\n");
                if(process.ExitCode!=0)result.Text=T("处理失败。请检查路径及 FFmpeg。","パスと FFmpeg を確認してください。","Check paths and FFmpeg.")+"\r\n"+result.Text;
            }
        } catch(Exception ex){result.Text=ex.Message;}
        finally {busy=false;commands.Enabled=files.Enabled=language.Enabled=true;}
    }
    ExportWindow()
    {
        Text="MoonKara Export";
        AutoScaleMode=AutoScaleMode.Font;
        Font=new Font("Segoe UI",10);StartPosition=FormStartPosition.CenterScreen;
        BackColor=Color.White;MinimumSize=new Size(795,605);ClientSize=new Size(854,635);
        FormClosing+=(s,e)=>{if(busy&&e.CloseReason==CloseReason.UserClosing)e.Cancel=true;};
        var shell=new TableLayoutPanel {Dock=DockStyle.Fill,Padding=new Padding(20),RowCount=5,ColumnCount=1};
        shell.RowStyles.Add(new RowStyle(SizeType.Absolute,45));shell.RowStyles.Add(new RowStyle(SizeType.Absolute,52));
        shell.RowStyles.Add(new RowStyle(SizeType.Absolute,292));shell.RowStyles.Add(new RowStyle(SizeType.Absolute,50));shell.RowStyles.Add(new RowStyle(SizeType.Percent,100));
        Controls.Add(shell);
        var head=new Panel {Dock=DockStyle.Fill};
        head.Controls.Add(new Label{Text="MoonKara   /   Export",Font=new Font("Segoe UI",16,FontStyle.Bold),ForeColor=Color.FromArgb(76,53,165),AutoSize=true});
        language.Dock=DockStyle.Right;head.Controls.Add(language);
        language.Items.AddRange(new[]{"简体中文","日本語","English"});
        language.SelectedIndex=Array.IndexOf(Codes,CultureInfo.CurrentUICulture.TwoLetterISOLanguageName);
        if(language.SelectedIndex<0)language.SelectedIndex=2;
        shell.Controls.Add(head);
        var guide=new Label{Dock=DockStyle.Fill};
        Localize(guide,"从工作台保存项目，再选择含原唱的视频或 WAV。选填伴奏可同时导出伴奏版，另加独立和声可混合第三版。输出目录必须是新目录。","プロジェクトと歌入りの動画または WAV を選択。伴奏、コーラスを指定すると追加版も書き出します。新しい出力先を指定してください。","Select a saved project and a video or WAV with vocals. Add backing and optional isolated harmony for additional versions. Choose a new output folder.");
        shell.Controls.Add(guide);
        files.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,179));files.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));files.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,55));
        AddField(0,"项目","プロジェクト","Project");
        AddField(1,"原唱视频 / WAV","歌入り動画 / WAV","Video / WAV");
        AddField(2,"伴奏（可选）","伴奏（任意）","Backing (optional)");
        AddField(3,"独立和声（可选）","コーラス（任意）","Harmony (optional)");
        AddField(4,"字体目录（可选）","フォント（任意）","Fonts (optional)");
        AddField(5,"新输出目录","新規出力フォルダー","New output folder");
        AddField(6,"FFmpeg（或用 PATH）","FFmpeg / PATH","FFmpeg / PATH");
        shell.Controls.Add(files);
        Localize(clean,"无字幕版","字幕なし","Clean");Localize(alpha,"透明字幕轨","透過字幕","Alpha overlay");
        foreach(var c in new[]{clean,alpha}) {c.Margin=new Padding(3,10,7,0);commands.Controls.Add(c);}
        AddCommand("sync","音轨诊断","音源比較","Compare");
        AddCommand("audit","字幕质检","字幕検査","Inspect");
        AddCommand("deliver","开始交付","書き出す","Deliver");
        shell.Controls.Add(commands);shell.Controls.Add(result);
        language.SelectedIndexChanged+=(s,e)=>{foreach(var f in labels)f();};
        foreach(var f in labels)f();
    }
    [STAThread]
    static int Main(string[] args)
    {
        Application.EnableVisualStyles();
        using(var window=new ExportWindow()){
            if(args.Length==1&&args[0]=="--check")return File.Exists(Cli)&&window.entries.All(e=>e!=null)?0:1;
            Application.Run(window);
        }
        return 0;
    }
}
