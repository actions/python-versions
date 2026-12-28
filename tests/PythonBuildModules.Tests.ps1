BeforeAll {
    . (Join-Path $PSScriptRoot 'python-build-modules.ps1')
}

Describe 'CPython build module validation' {
    It 'reports missing extensions in both legacy and modern logs' -TestCases @(
        @{ Header = 'Failed to build these modules:' }
        @{ Header = 'The necessary bits to build these optional modules were not found:' }
    ) {
        $log = Join-Path $TestDrive 'build_output.txt'
        @"
$Header
_decimal                 _uuid
_zstd
To find the necessary bits, look in configure.ac and config.log.

"@ | Set-Content -LiteralPath $log

        $failures = @(Get-PythonBuildModuleFailures -Path $log -Version '3.15.3' -Platform 'linux-26.04')
        $failures | Should -HaveCount 3
        $failures | Should -Contain '_decimal'
        $failures | Should -Contain '_uuid'
        $failures | Should -Contain '_zstd'
    }

    It 'reports modules that were built but failed to import' {
        $log = Join-Path $TestDrive 'build_output.txt'
        "Following modules built successfully but were removed because they could not be imported:`r`n_sqlite3`r`n`r`nChecked 114 modules (0 missing, 1 failed on import)" |
            Set-Content -LiteralPath $log -NoNewline
        @(Get-PythonBuildModuleFailures -Path $log -Version '3.14.11' -Platform 'linux-24.04') | Should -Be @('_sqlite3')
    }

    It 'accepts a clean summary or the empty log shipped with macOS packages' -TestCases @(
        @{ Content = 'Checked 114 modules (36 built-in, 77 shared, 1 n/a on linux-x86_64, 0 disabled, 0 missing, 0 failed on import)'; Platform = 'linux-24.04' }
        @{ Content = ''; Platform = 'darwin' }
    ) {
        $log = Join-Path $TestDrive 'build_output.txt'
        Set-Content -LiteralPath $log -Value $Content -NoNewline
        @(Get-PythonBuildModuleFailures -Path $log -Version '3.14.11' -Platform $Platform) | Should -BeNullOrEmpty
    }

    It 'fails when the summary reports a failure without a complete list' -TestCases @(
        @{ Counts = '2 missing, 0 failed on import' }
        @{ Counts = '1 missing, 1 failed on import' }
    ) {
        $log = Join-Path $TestDrive 'build_output.txt'
        @"
The necessary bits to build these optional modules were not found:
nis

Checked 111 modules (31 built-in, 77 shared, 1 n/a on linux-x86_64, 0 disabled, $Counts)
"@ | Set-Content -LiteralPath $log

        $failures = @(Get-PythonBuildModuleFailures -Path $log -Version '3.12.16' -Platform 'linux-26.04')
        $failures | Should -HaveCount 1
        $failures[0] | Should -Match 'without naming them'
    }

    It 'scopes the NIS exception to affected runners and Python series' -TestCases @(
        @{ Version = '3.12.16'; Platform = 'linux-26.04'; FailureCount = 0 }
        @{ Version = '3.12.16'; Platform = 'rhel-10'; FailureCount = 0 }
        @{ Version = '3.12.16'; Platform = 'linux-24.04'; FailureCount = 1 }
        @{ Version = '3.13.0-alpha.1'; Platform = 'linux-26.04'; FailureCount = 1 }
    ) {
        $log = Join-Path $TestDrive 'build_output.txt'
        @'
The necessary bits to build these optional modules were not found:
nis

Checked 111 modules (31 built-in, 78 shared, 1 n/a on linux-x86_64, 0 disabled, 1 missing, 0 failed on import)
'@ | Set-Content -LiteralPath $log

        @(Get-PythonBuildModuleFailures -Path $log -Version $Version -Platform $Platform) | Should -HaveCount $FailureCount
    }

    It 'deduplicates multiple build passes and keeps the prerelease Tk exception scoped' {
        $log = Join-Path $TestDrive 'build_output.txt'
        @'
Failed to build these modules:
_tkinter    _decimal
running build_scripts

Failed to build these modules:
_tkinter    _decimal
running build_scripts
'@ | Set-Content -LiteralPath $log

        @(Get-PythonBuildModuleFailures -Path $log -Version '3.10.0-alpha.1' -Platform 'linux-22.04') | Should -Be @('_decimal')
        @(Get-PythonBuildModuleFailures -Path $log -Version '3.10.0' -Platform 'linux-22.04') | Should -Contain '_tkinter'
    }
}
