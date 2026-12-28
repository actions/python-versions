function Get-PythonBuildModuleFailures {
    param (
        [Parameter(Mandatory)]
        [string] $Path,
        [Parameter(Mandatory)]
        [semver] $Version,
        [Parameter(Mandatory)]
        [string] $Platform
    )

    $content = [string](Get-Content -LiteralPath $Path -Raw -ErrorAction Stop)
    $missingHeader = 'The necessary bits to build these optional modules were not found|Failed to build these modules'
    $importHeader = 'Following modules built successfully but were removed because they could not be imported'
    $missingModules = @(Get-PythonBuildModuleNames -Content $content -Header $missingHeader)
    $failedImports = @(Get-PythonBuildModuleNames -Content $content -Header $importHeader)

    # CPython can report the same failures in the profile and optimized builds.
    # A nonzero summary with absent or incomplete module lists must still fail.
    $summaries = [regex]::Matches($content, '(?m)^Checked \d+ modules \([^\r\n]*, (\d+) missing, (\d+) failed on import\)')
    foreach ($summary in $summaries) {
        if ([int]$summary.Groups[1].Value -gt $missingModules.Count -or
            [int]$summary.Groups[2].Value -gt $failedImports.Count) {
            'CPython reported additional missing modules or import failures without naming them'
            break
        }
    }

    $series = [semver]"$($Version.Major).$($Version.Minor).0"
    $modules = @($missingModules + $failedImports | Sort-Object -Unique)
    foreach ($module in $modules) {
        if ($module -in $failedImports) {
            $module
            continue
        }

        # Preserve the existing _tkinter exception for Python 3.10+ prereleases.
        if ($module -eq '_tkinter' -and $series -ge [semver]'3.10.0' -and $Version.PreReleaseLabel) {
            continue
        }

        # These runners ship pre-3.13 builds without the legacy NIS extension.
        if ($module -eq 'nis' -and $series -lt [semver]'3.13.0' -and $Platform -match '^(linux-26\.04|rhel-(9|10))$') {
            continue
        }

        $module
    }
}

function Get-PythonBuildModuleNames {
    param (
        [AllowEmptyString()]
        [string] $Content,
        [string] $Header
    )

    $name = '[A-Za-z_][A-Za-z_0-9]*'
    $row = "(?![ \t]*running[ \t]+build_scripts)[ \t]*$name(?:[ \t]+$name)*[ \t]*(?:\r?\n|\z)"
    [regex]::Matches($Content, "(?m)^(?:$Header):[ \t]*\r?\n(?<names>(?:$row)+)") | ForEach-Object {
        $_.Groups['names'].Value.Trim() -split '\s+'
    } | Sort-Object -Unique
}
