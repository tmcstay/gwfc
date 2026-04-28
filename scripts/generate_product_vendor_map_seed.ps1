$ErrorActionPreference = 'Stop'

$csvPath = "c:\Users\Tony\OneDrive\AWM\GWFC\GWFC\Marketplace\Supabase Transition\export_All-PRODUCTS--_2026-04-02_00-02-12.csv"
$outPath = "c:\Users\Tony\Documents\gwfc\supabase\migrations\013_import_product_vendor_map_seed.sql"

$rows = Import-Csv -Path $csvPath

function SqlText([string]$value) {
  if ([string]::IsNullOrWhiteSpace($value)) { return 'NULL' }
  $escaped = $value.Trim().Replace("'", "''")
  return "'$escaped'"
}

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('-- Bubble CSV import: product vendor mapping -> public.product_vendor_map')
[void]$sb.AppendLine('-- Source file: export_All-PRODUCTS--_2026-04-02_00-02-12.csv')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('WITH src (source_bubble_id, vendor_name, vendor_code) AS (')
[void]$sb.AppendLine('  VALUES')

$valuesLines = New-Object System.Collections.Generic.List[string]
foreach ($row in $rows) {
  $valuesLines.Add("    (" + (SqlText ([string]$row.'unique id')) + ", " + (SqlText ([string]$row.'VENDOR')) + ", " + (SqlText ([string]$row.'VENDOR CODE')) + ")") | Out-Null
}
[void]$sb.AppendLine(($valuesLines -join ",`n"))
[void]$sb.AppendLine(')')
[void]$sb.AppendLine('INSERT INTO public.product_vendor_map (')
[void]$sb.AppendLine('  gw_product_id, source_bubble_id, vendor_name, vendor_code, vendor_company_id, updated_at')
[void]$sb.AppendLine(')')
[void]$sb.AppendLine('SELECT')
[void]$sb.AppendLine("  staging.uuid_from_text('gw_products', source_bubble_id),")
[void]$sb.AppendLine('  source_bubble_id,')
[void]$sb.AppendLine('  nullif(btrim(vendor_name), ''''),')
[void]$sb.AppendLine('  nullif(btrim(vendor_code), ''''),')
[void]$sb.AppendLine('  c.id,')
[void]$sb.AppendLine('  now()')
[void]$sb.AppendLine('FROM src s')
[void]$sb.AppendLine('LEFT JOIN public.companies c ON c.company_name = nullif(btrim(s.vendor_name), '''')')
[void]$sb.AppendLine('ON CONFLICT (gw_product_id) DO UPDATE')
[void]$sb.AppendLine('SET')
[void]$sb.AppendLine('  source_bubble_id = EXCLUDED.source_bubble_id,')
[void]$sb.AppendLine('  vendor_name = EXCLUDED.vendor_name,')
[void]$sb.AppendLine('  vendor_code = EXCLUDED.vendor_code,')
[void]$sb.AppendLine('  vendor_company_id = EXCLUDED.vendor_company_id,')
[void]$sb.AppendLine('  updated_at = now();')

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Resolve-Path (Split-Path $outPath -Parent)).Path + "\" + (Split-Path $outPath -Leaf), $sb.ToString(), $utf8NoBom)
Write-Output "Wrote migration: $outPath"
Write-Output "Rows: $($rows.Count)"
