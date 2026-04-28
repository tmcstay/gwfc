#!/usr/bin/env pwsh
<#
.SYNOPSIS
Generates a single SQL script that resets the database and applies all migrations in order.

.DESCRIPTION
Reads all migration files (001-029) from supabase/migrations/ and creates a master
SQL file that:
1. Drops all existing tables, types, and functions in the public schema
2. Applies all migrations sequentially

.EXAMPLE
.\scripts\generate-reset-migrations.ps1
#>

param(
    [string]$OutputFile = "./RESET_AND_APPLY_MIGRATIONS.sql"
)

$MigrationsDir = "./supabase/migrations"
$OutputPath = Resolve-Path $OutputFile -ErrorAction SilentlyContinue
if (-not $OutputPath) {
    $OutputPath = Join-Path (Get-Location) $OutputFile
}

Write-Host "Generating reset + migrations script..." -ForegroundColor Cyan
Write-Host "Migrations dir: $MigrationsDir"
Write-Host "Output file: $OutputPath"

# Create the cleanup header with corrected SQL syntax
$sql = @'
-- ============================================
-- GWFC DATABASE RESET + MIGRATIONS
-- ============================================
-- This script:
-- 1. Drops all existing tables, types, and functions in public schema
-- 2. Applies all 30 migrations in order
--
-- WARNING: All data in public schema will be deleted
-- Run this in Supabase SQL Editor to initialize a fresh database
-- ============================================

-- Step 1: Drop all existing objects in public schema (cleanup)
DO $$
DECLARE
    r RECORD;
BEGIN
    -- Drop all tables (cascade will handle dependencies)
    FOR r IN (SELECT tablename FROM pg_tables WHERE schemaname = 'public') LOOP
        EXECUTE 'DROP TABLE IF EXISTS ' || quote_ident(r.tablename) || ' CASCADE';
    END LOOP;

    -- Drop all types (enums)
    FOR r IN (SELECT typname FROM pg_type WHERE typnamespace = (SELECT oid FROM pg_namespace WHERE nspname = 'public') AND typtype = 'e') LOOP
        EXECUTE 'DROP TYPE IF EXISTS ' || quote_ident(r.typname) || ' CASCADE';
    END LOOP;

    -- Drop all functions
    FOR r IN (SELECT p.proname, pg_catalog.pg_get_function_arguments(p.oid) as args FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public') LOOP
        EXECUTE 'DROP FUNCTION IF EXISTS ' || quote_ident(r.proname) || '(' || r.args || ') CASCADE';
    END LOOP;
END $$;

COMMIT;

-- ============================================
-- MIGRATIONS START HERE
-- ============================================

'@

# Get migration files in order: 001, 002, ..., 029, then 20260416120000
$migrationFiles = @()

# Add numbered migrations 001-029
for ($i = 1; $i -le 29; $i++) {
    $num = $i.ToString("000")
    $pattern = "${num}_*.sql"
    $files = Get-ChildItem -Path $MigrationsDir -Filter $pattern -ErrorAction SilentlyContinue
    if ($files) {
        $migrationFiles += $files | Sort-Object Name
    }
}

# Add dated migrations (like 20260416120000)
$datedFiles = Get-ChildItem -Path $MigrationsDir -Filter "2026*.sql" -ErrorAction SilentlyContinue
if ($datedFiles) {
    $migrationFiles += $datedFiles | Sort-Object Name
}

if ($migrationFiles.Count -eq 0) {
    Write-Host "ERROR: No migration files found in $MigrationsDir" -ForegroundColor Red
    exit 1
}

Write-Host "Found $($migrationFiles.Count) migration files:" -ForegroundColor Green

# Read and concatenate each migration
foreach ($file in $migrationFiles) {
    $fileName = $file.Name
    Write-Host "  - $fileName" -ForegroundColor Gray

    # Add migration header comment
    $sql += @"
-- ============================================
-- Migration: $fileName
-- ============================================

"@

    # Read the file content
    $content = Get-Content -Path $file.FullName -Raw

    # Add the content
    $sql += $content + "`n`n"
}

# Write to output file
try {
    Set-Content -Path $OutputPath -Value $sql -Encoding UTF8
    Write-Host "SUCCESS: Script generated!" -ForegroundColor Green
    Write-Host "Output: $OutputPath" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "NEXT STEPS:" -ForegroundColor Yellow
    Write-Host "  1. Open the file: $OutputPath" -ForegroundColor White
    Write-Host "  2. Copy the entire contents" -ForegroundColor White
    Write-Host "  3. Go to Supabase SQL Editor" -ForegroundColor White
    Write-Host "  4. Paste and run the script" -ForegroundColor White
}
catch {
    Write-Host "ERROR writing output file: $_" -ForegroundColor Red
    exit 1
}
