function Sort-PrismModule
{
    <#
    .SYNOPSIS
    Sorts module results so newer prerelease versions (such as rc10 or newer PublishedDate) sort ahead of older ones (such as rc9).
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromPipeline)]
        [Object] $Module
    )

    begin
    {
        Set-StrictMode -Version 'Latest'
        $items = [System.Collections.Generic.List[Object]]::new()
    }

    process
    {
        if ($null -ne $Module)
        {
            $items.Add($Module)
        }
    }

    end
    {
        if ($items.Count -le 1)
        {
            foreach ($item in $items)
            {
                $item | Write-Output
            }
            return
        }

        $decorated = foreach ($index in 0..($items.Count - 1))
        {
            $candidate = $items[$index]
            $rawVersion = [string]$candidate.Version
            $baseVersionPart = ($rawVersion -split '[-+]', 2)[0]
            [Version]$parsedVersion = $null
            if (-not [Version]::TryParse($baseVersionPart, [ref]$parsedVersion))
            {
                $parsedVersion = [Version]::new(0, 0, 0, 0)
            }
            else
            {
                $build = if ($parsedVersion.Build -lt 0) { 0 } else { $parsedVersion.Build }
                $revision = if ($parsedVersion.Revision -lt 0) { 0 } else { $parsedVersion.Revision }
                $parsedVersion = [Version]::new($parsedVersion.Major, $parsedVersion.Minor, $build, $revision)
            }

            $prereleaseLabel = ''
            if ($rawVersion -match '^[^-+]+-([^+]+)')
            {
                $prereleaseLabel = $Matches[1]
            }
            $isStable = [string]::IsNullOrEmpty($prereleaseLabel)

            $publishedAt = [DateTimeOffset]::MinValue
            $pubProp = $candidate.PSObject.Properties['PublishedDate']
            if ($null -ne $pubProp -and $null -ne $pubProp.Value)
            {
                if ($pubProp.Value -is [DateTimeOffset])
                {
                    $publishedAt = $pubProp.Value
                }
                elseif ($pubProp.Value -is [DateTime])
                {
                    $publishedAt = [DateTimeOffset]$pubProp.Value.ToUniversalTime()
                }
                else
                {
                    [DateTimeOffset]::TryParse([string]$pubProp.Value, [ref]$publishedAt) | Out-Null
                }
            }

            $naturalPrerelease = [regex]::Replace(
                $prereleaseLabel,
                '\d+',
                { param($m) $m.Value.PadLeft(20, '0') }
            )

            [pscustomobject]@{
                Module            = $candidate
                CoreVersion       = $parsedVersion
                IsStable          = if ($isStable) { 1 } else { 0 }
                PublishedTicks    = $publishedAt.UtcTicks
                NaturalPrerelease = $naturalPrerelease
                OriginalOrder     = -1 * $index
            }
        }

        $decorated |
            Sort-Object -Property `
                @{ Expression = 'CoreVersion'; Descending = $true }, `
                @{ Expression = 'IsStable'; Descending = $true }, `
                @{ Expression = 'PublishedTicks'; Descending = $true }, `
                @{ Expression = 'NaturalPrerelease'; Descending = $true }, `
                @{ Expression = 'OriginalOrder'; Descending = $true } |
            Select-Object -ExpandProperty 'Module'
    }
}
