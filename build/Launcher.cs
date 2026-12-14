// EJC Optimizer - lançador .exe
// Leva o EJC-Optimizer.ps1 embutido, salva numa pasta temporária e abre com o Windows PowerShell.
// O app.manifest faz o Windows pedir permissão de administrador ao abrir.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Text;
using System.Windows.Forms;

[assembly: AssemblyTitle("EJC Optimizer")]
[assembly: AssemblyDescription("Otimizador para Windows 10 e Windows 11")]
[assembly: AssemblyCompany("EJC INFORMÁTICA")]
[assembly: AssemblyProduct("EJC Optimizer")]
[assembly: AssemblyCopyright("Copyright (c) 2026 EJC INFORMÁTICA - Licença MIT")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        try
        {
            string script;
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("EJC-Optimizer.ps1"))
            using (StreamReader r = new StreamReader(s, Encoding.UTF8))
            {
                script = r.ReadToEnd();
            }

            string pasta = Path.Combine(Path.GetTempPath(), "EJC-Optimizer");
            Directory.CreateDirectory(pasta);
            string arquivo = Path.Combine(pasta, "EJC-Optimizer.ps1");
            File.WriteAllText(arquivo, script, new UTF8Encoding(true));

            StringBuilder extra = new StringBuilder();
            foreach (string a in args)
            {
                extra.Append(" \"").Append(a.Replace("\"", "")).Append("\"");
            }

            string powershell = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),
                                             @"WindowsPowerShell\v1.0\powershell.exe");
            ProcessStartInfo psi = new ProcessStartInfo(powershell,
                "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + arquivo + "\"" + extra);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            Process.Start(psi);
            return 0;
        }
        catch (Exception ex)
        {
            MessageBox.Show("Não foi possível abrir o EJC Optimizer:\n\n" + ex.Message,
                            "EJC Optimizer", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
