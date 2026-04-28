#!/usr/bin/env pwsh
<#
.SYNOPSIS
Generates a SQL script with schema-only migrations (001-002) + clearance module.

.DESCRIPTION
Reads migrations 001-002 and the clearance module from supabase/migrations/
and creates a master SQL file that:
1. Drops all existing tables, types, and functions in public schema
2. Applies schema-only migrations (001-002: tables, enums, auth trigger only)
3. Applies clearance module migration

Skips migration 003+ which contain data imports.

.EXAMPLE
.\scripts\generate-schema-only.ps1
#>

param(
    [string]$OutputFile = "./SCHEMA_ONLY_AND_CLEARANCE.sql"
)

$MigrationsDir = "./supabase/migrations"
$OutputPath = Resolve-Path $OutputFile -ErrorAction SilentlyContinue
if (-not $OutputPath) {
    $OutputPath = Join-Path (Get-Location) $OutputFile
}

Write-Host "Generating schema-only + clearance migrations script..." -ForegroundColor Cyan
Write-Host "Migrations dir: $MigrationsDir"
Write-Host "Output file: $OutputPath"

# Create the cleanup header with corrected SQL syntax
$sql = @'
-- ============================================
-- GWFC SCHEMA-ONLY + CLEARANCE MODULE
-- ============================================
-- This script:
-- 1. Drops all existing tables, types, and functions in public schema
-- 2. Applies schema-only migrations (001-002)
-- 3. Applies clearance module migration
--
-- Includes: tables, enums, auth triggers, locations table
-- Skips: all data imports (003-029)
--
-- WARNING: All data in public schema will be deleted
-- Run this in Supabase SQL Editor to initialize database schema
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

# Get migration files: 001-002 + 20260416120000 (clearance)
$migrationFiles = @()

# Add schema-only migrations 001-002
for ($i = 1; $i -le 2; $i++) {
    $num = $i.ToString("000")
    $pattern = "${num}_*.sql"
    $files = Get-ChildItem -Path $MigrationsDir -Filter $pattern -ErrorAction SilentlyContinue
    if ($files) {
        $migrationFiles += $files | Sort-Object Name
    }
}

# Add clearance module migration (20260416120000)
$clearanceFile = Get-ChildItem -Path $MigrationsDir -Filter "20260416120000_*.sql" -ErrorAction SilentlyContinue
if ($clearanceFile) {
    $migrationFiles += $clearanceFile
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
    Write-Host ""
    Write-Host "Expected time: 2-3 seconds to complete" -ForegroundColor Cyan
}
catch {
    Write-Host "ERROR writing output file: $_" -ForegroundColor Red
    exit 1
}
