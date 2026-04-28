# Generate seed migration for WA Codes
# Usage: .\scripts\generate_wa_codes_seed_migration.ps1

$csvPath = "C:\Users\Tony\OneDrive\AWM\GWFC\GWFC\Marketplace\Supabase Transition\export_All-WA-Codes-modified--_2026-04-02_01-01-05.csv"
$outputPath = ".\supabase\migrations\015_import_wa_codes_raw_seed.sql"

function ConvertTo-SqlLiteralString {
    param([string]$Value)

    if ([string]::IsNullOrEmpty($Value)) {
        return 'NULL'
    }

    $escaped = $Value.Replace('\\', '\\\\').Replace("'", "''")
    return "E'" + $escaped + "'"
}

function ConvertTo-SqlLiteralBoolean {
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return 'false'
    }

    $normalized = $Value.Trim().ToLowerInvariant()
    switch ($normalized) {
        'yes' { return 'true' }
        '1' { return 'true' }
        'true' { return 'true' }
        default { return 'false' }
    }
}

function ConvertTo-SqlLiteralTimestamp {
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return 'NULL'
    }

    try {
        $date = [DateTime]::Parse($Value)
        return "'" + $date.ToString('yyyy-MM-dd HH:mm:ss') + "'::TIMESTAMP WITH TIME ZONE"
    }
    catch {
        return 'NULL'
    }
}

# Read CSV
$csv = Import-Csv -Path $csvPath -Encoding UTF8

# Start SQL migration
$sqlContent = @"
-- Seed WA Codes raw data from Bubble export
-- Total records: $($csv.Count)

BEGIN;

"@

$count = 0
foreach ($row in $csv) {
    $count++

    $available = ConvertTo-SqlLiteralString $row.Available
    $branch = ConvertTo-SqlLiteralString $row.Branch
    $branchContact = ConvertTo-SqlLiteralString $row."Branch Contact"
    $category = ConvertTo-SqlLiteralString $row.CATEGORY
    $critical = ConvertTo-SqlLiteralBoolean $row.Critical
    $group = ConvertTo-SqlLiteralString $row.GROUP
    $gwListing = ConvertTo-SqlLiteralString $row."GW Listing"
    $originalGwUid = ConvertTo-SqlLiteralString $row."Original GW UID"
    $type = ConvertTo-SqlLiteralString $row.TYPE
    $waCode = ConvertTo-SqlLiteralString $row."WA Code"
    $waCodeAlt1 = ConvertTo-SqlLiteralString $row."WA Code Alt 1"
    $waCodeAlt2 = ConvertTo-SqlLiteralString $row."WA Code Alt 2"
    $waDescription = ConvertTo-SqlLiteralString $row."WA Description"
    $waterAuthority = ConvertTo-SqlLiteralString $row."Water Authority"
    $zzSort = ConvertTo-SqlLiteralString $row.zzSort
    $creationDate = ConvertTo-SqlLiteralTimestamp $row."Creation Date"
    $modifiedDate = ConvertTo-SqlLiteralTimestamp $row."Modified Date"
    $slug = ConvertTo-SqlLiteralString $row.Slug
    $creator = ConvertTo-SqlLiteralString $row.Creator
    $bubbleId = ConvertTo-SqlLiteralString $row."unique id"

    $sqlContent += "INSERT INTO staging.wa_codes_raw (available, branch, branch_contact, category, critical, ""group"", gw_listing, original_gw_uid, type, wa_code, wa_code_alt_1, wa_code_alt_2, wa_description, water_authority, zz_sort, creation_date, modified_date, slug, creator, bubble_id) VALUES ($available, $branch, $branchContact, $category, $critical, $group, $gwListing, $originalGwUid, $type, $waCode, $waCodeAlt1, $waCodeAlt2, $waDescription, $waterAuthority, $zzSort, $creationDate, $modifiedDate, $slug, $creator, $bubbleId);`n"
}

# End transaction
$sqlContent += @"

COMMIT;
"@

# Write to file
Set-Content -Path $outputPath -Value $sqlContent -Encoding UTF8
Write-Host "Generated migration file: $outputPath"
Write-Host "Total rows seeded: $count"
Write-Host "File size: $((Get-Item $outputPath).Length) bytes"
