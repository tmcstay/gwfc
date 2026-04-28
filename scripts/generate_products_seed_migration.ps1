$ErrorActionPreference = 'Stop'

$csvPath = "c:\Users\Tony\OneDrive\AWM\GWFC\GWFC\Marketplace\Supabase Transition\export_All-PRODUCTS--_2026-04-02_00-02-12.csv"
$outPath = "c:\Users\Tony\Documents\gwfc\supabase\migrations\008_import_products_raw_seed.sql"

$rows = Import-Csv -Path $csvPath

$columns = @(
  'bubble_id','name','description','brand','family','manufacturer','sort','comments',
  'type_bubble_id','category_bubble_id','group_bubble_id',
  'dn_primary','dn_secondary','od_mm','od_start','od_end','offtake_dn','offtake_mm',
  'length_mm','weight_kg','turns_to_close','range','range1_min','range1_max',
  'end_type','pressure','flange_type','flanges','coating','liner','seat','stem','disc',
  'wedge','seal','closure','bypass','barrel','offset_type','top_mount','angle',
  'condition','location','sale_type','is_archived','created_at','updated_at'
)

function SqlText([string]$value) {
  if ([string]::IsNullOrWhiteSpace($value)) {
    return 'NULL'
  }

  $escaped = $value.Trim().Replace("'", "''")
  return "'$escaped'"
}

function ParseRange([string]$value) {
  if ([string]::IsNullOrWhiteSpace($value)) {
    return @($null, $null)
  }

  $m = [regex]::Match($value, '\[\s*([^,\]]+)\s*,\s*([^\]]+)\s*\]')
  if (-not $m.Success) {
    return @($null, $null)
  }

  return @($m.Groups[1].Value, $m.Groups[2].Value)
}

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('-- Bubble CSV import: products -> staging.gw_products_raw')
[void]$sb.AppendLine('-- Source file: export_All-PRODUCTS--_2026-04-02_00-02-12.csv')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('INSERT INTO staging.gw_products_raw (')
[void]$sb.AppendLine('  ' + ($columns -join ",`n  "))
[void]$sb.AppendLine(')')
[void]$sb.AppendLine('VALUES')

$valuesLines = New-Object System.Collections.Generic.List[string]

foreach ($row in $rows) {
  $rangeParsed = ParseRange $row.'RANGE1'
  $rangeMin = $rangeParsed[0]
  $rangeMax = $rangeParsed[1]

  $desc = [string]$row.'DESCRIPTION'
  $name = if ([string]::IsNullOrWhiteSpace($desc)) { [string]$row.'zzID-key' } else { $desc }

  $record = @{
    bubble_id          = [string]$row.'unique id'
    name               = $name
    description        = [string]$row.'DESCRIPTION'
    brand              = [string]$row.'BRAND'
    family             = [string]$row.'FAMILY'
    manufacturer       = [string]$row.'MANUFACTURER'
    sort               = [string]$row.'SORT'
    comments           = [string]$row.'COMMENTS'
    type_bubble_id     = [string]$row.'TYPE'
    category_bubble_id = [string]$row.'CATEGORY'
    group_bubble_id    = [string]$row.'GROUP'
    dn_primary         = [string]$row.'DN'
    dn_secondary       = [string]$row.'OFFTAKE'
    od_mm              = [string]$row.'OD'
    od_start           = [string]$row.'OD-START'
    od_end             = [string]$row.'OD-END'
    offtake_dn         = [string]$row.'OFFTAKE'
    offtake_mm         = $null
    length_mm          = [string]$row.'LENGTH (mm)'
    weight_kg          = [string]$row.'WEIGHT (kg)'
    turns_to_close     = [string]$row.'TURNS TO CLOSE'
    range              = [string]$row.'RANGE'
    range1_min         = [string]$rangeMin
    range1_max         = [string]$rangeMax
    end_type           = [string]$row.'END TYPE'
    pressure           = [string]$row.'PRESSURE'
    flange_type        = [string]$row.'FLANGE TYPE'
    flanges            = [string]$row.'FLANGES'
    coating            = [string]$row.'COATING'
    liner              = [string]$row.'LINER'
    seat               = [string]$row.'SEAT'
    stem               = [string]$row.'STEM'
    disc               = [string]$row.'DISC'
    wedge              = [string]$row.'WEDGE'
    seal               = [string]$row.'SEAL'
    closure            = [string]$row.'CLOSURE'
    bypass             = [string]$row.'BYPASS'
    barrel             = [string]$row.'BARREL'
    offset_type        = [string]$row.'OFFSET'
    top_mount          = [string]$row.'TOP MOUNT'
    angle              = [string]$row.'ANGLE'
    condition          = [string]$row.'CONDITION'
    location           = [string]$row.'LOCATION'
    sale_type          = [string]$row.'SALE TYPE'
    is_archived        = [string]$row.'zz-archive'
    created_at         = [string]$row.'Creation Date'
    updated_at         = [string]$row.'Modified Date'
  }

  $vals = $columns | ForEach-Object { SqlText ([string]$record[$_]) }
  $valuesLines.Add('  (' + ($vals -join ', ') + ')') | Out-Null
}

[void]$sb.AppendLine(($valuesLines -join ",`n"))
[void]$sb.AppendLine('ON CONFLICT (bubble_id) DO UPDATE')
[void]$sb.AppendLine('SET')
$setLines = $columns | Where-Object { $_ -ne 'bubble_id' } | ForEach-Object { "  $_ = EXCLUDED.$_" }
[void]$sb.AppendLine(($setLines -join ",`n"))
[void]$sb.AppendLine(';')

$sb.ToString() | Set-Content -Path $outPath -Encoding UTF8
Write-Output "Wrote migration: $outPath"
Write-Output "Rows: $($rows.Count)"
