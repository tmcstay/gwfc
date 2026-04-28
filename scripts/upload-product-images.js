#!/usr/bin/env node

/**
 * Upload product images from local folder to Supabase Storage
 * and link them to products in the database.
 * 
 * CSV has zzImage_No field which maps to "Image N.png" files
 */

const { createClient } = require('@supabase/supabase-js');
const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');
require('dotenv').config({ path: '.env.local' });

const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

const PRODUCTS_CSV = `C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Supabase Transition\\export_All-PRODUCTS--_2026-04-02_00-02-12.csv`;
const IMAGES_DIR = `C:\\Users\\Tony\\OneDrive\\AWM\\GWFC\\GWFC\\Marketplace\\Marketing\\Images\\Products`;
const STORAGE_BUCKET = 'product-images';

(async () => {
  try {
    console.log('Loading Products CSV...');
    const csvData = execSync(`powershell -Command "Import-Csv '${PRODUCTS_CSV}' | ConvertTo-Json"`, {
      encoding: 'utf-8',
      maxBuffer: 10 * 1024 * 1024
    });
    const products = JSON.parse(csvData);
    console.log(`  Loaded ${products.length} product rows\n`);

    // Build a map by zzOrig-UID -> zzImage_No
    const imageByOrigUid = new Map();
    const imageNos = new Set();
    
    for (const row of products) {
      const origUid = row['zzOrig-UID'] ? String(row['zzOrig-UID']).trim() : null;
      const imageNo = row['zzImage_No'] ? String(row['zzImage_No']).trim() : null;
      
      if (origUid && imageNo) {
        imageByOrigUid.set(origUid, imageNo);
        imageNos.add(imageNo);
      }
    }

    console.log(`Found ${imageByOrigUid.size} products with zzImage_No values`);
    console.log(`Unique image numbers: ${Array.from(imageNos).sort((a, b) => parseInt(a) - parseInt(b)).join(', ')}\n`);

    // Get all gw_products with source_bubble_id
    console.log('Fetching gw_products and product_vendor_map from database...');
    const { data: gwProducts, error: gwErr } = await supabase
      .from('gw_products')
      .select('id, is_archived')
      .eq('is_archived', false);

    if (gwErr) throw new Error(`Failed to load gw_products: ${gwErr.message}`);
    console.log(`  Found ${gwProducts.length} active GW products\n`);

    // Get product_vendor_map to link bubble IDs to gw_product_ids
    const { data: productMap, error: pmErr } = await supabase
      .from('product_vendor_map')
      .select('source_bubble_id, gw_product_id');

    if (pmErr) throw new Error(`Failed to load product_vendor_map: ${pmErr.message}`);
    
    const gwProductIdByBubbleId = new Map(productMap.map(row => [row.source_bubble_id, row.gw_product_id]));

    console.log('Starting image upload and linking...\n');

    let uploaded = 0;
    let linked = 0;
    let skipped = 0;
    const errors = [];

    for (const [origUid, imageNo] of imageByOrigUid) {
      const imagePath = path.join(IMAGES_DIR, `Image ${imageNo}.png`);
      
      if (!fs.existsSync(imagePath)) {
        console.log(`  ⚠ Image file not found: Image ${imageNo}.png`);
        skipped++;
        continue;
      }

      // Get gw_product_id from product_vendor_map via zzOrig-UID
      const gwProductId = gwProductIdByBubbleId.get(origUid);
      if (!gwProductId) {
        console.log(`  ⚠ No GW product found for zzOrig-UID ${origUid}`);
        skipped++;
        continue;
      }

      try {
        // Read image file
        const imageBuffer = fs.readFileSync(imagePath);
        const fileName = `products/${gwProductId}/image.png`;

        // Upload to Supabase Storage
        const { data, error: uploadErr } = await supabase
          .storage
          .from(STORAGE_BUCKET)
          .upload(fileName, imageBuffer, {
            contentType: 'image/png',
            upsert: true
          });

        if (uploadErr) {
          errors.push({ imageNo, reason: uploadErr.message });
          console.log(`  ✗ Upload failed for Image ${imageNo}: ${uploadErr.message}`);
          continue;
        }

        // Get public URL
        const { data: { publicUrl } } = supabase
          .storage
          .from(STORAGE_BUCKET)
          .getPublicUrl(fileName);

        // Upsert into product_images
        const { error: insertErr } = await supabase
          .from('product_images')
          .insert({
            gw_product_id: gwProductId,
            storage_url: publicUrl,
            sort_order: 1
          });

        if (insertErr) {
          errors.push({ imageNo, reason: insertErr.message });
          console.log(`  ✗ DB insert failed for Image ${imageNo}: ${insertErr.message}`);
          continue;
        }

        uploaded++;
        linked++;
        console.log(`  ✓ Image ${imageNo} → ${gwProductId}`);
      } catch (err) {
        errors.push({ imageNo, reason: err.message });
        console.log(`  ✗ Error for Image ${imageNo}: ${err.message}`);
      }
    }

    console.log('\n' + '='.repeat(80));
    console.log('RESULTS');
    console.log('='.repeat(80));
    console.log(`Uploaded: ${uploaded}`);
    console.log(`Linked to products: ${linked}`);
    console.log(`Skipped: ${skipped}`);
    if (errors.length > 0) {
      console.log(`Errors: ${errors.length}`);
      errors.slice(0, 5).forEach(e => console.log(`  - Image ${e.imageNo}: ${e.reason}`));
    }

  } catch (err) {
    console.error('Fatal error:', err.message);
    process.exit(1);
  }
})();
