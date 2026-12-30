using Tiny11Builder.Core;
using Xunit;

namespace Tiny11Builder.Core.Tests;

public sealed class ProcessRunnerEnvironmentTests
{
    // PowerShell 7 exports a module path whose modules hide Get-FileHash from Windows PowerShell 5.1.
    [Theory]
    [InlineData(@"C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe", false)]
    [InlineData("PowerShell.EXE", false)]
    [InlineData("pwsh", true)]
    [InlineData("dism.exe", true)]
    public void Only_Windows_PowerShell_drops_the_inherited_module_path(string executable, bool inherited)
    {
        var original = Environment.GetEnvironmentVariable("PSModulePath");
        try
        {
            Environment.SetEnvironmentVariable("PSModulePath", original ?? Path.GetTempPath());
            var info = ProcessRunner.CreateStartInfo(executable, ["-NoProfile"]);
            Assert.Equal(inherited, info.Environment.ContainsKey("PSModulePath"));
            Assert.Equal(["-NoProfile"], info.ArgumentList);
        }
        finally { Environment.SetEnvironmentVariable("PSModulePath", original); }
    }
}
