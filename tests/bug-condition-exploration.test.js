/**
 * Bug Condition Exploration Test
 *
 * Property 1: Bug Condition — URL do Tile OpenStreetMap Retorna 403 via file://
 *
 * This test encodes the EXPECTED (correct) behavior:
 *   The L.tileLayer() call should NOT use openstreetmap.org tiles,
 *   and SHOULD use a Referer-agnostic provider like basemaps.cartocdn.com.
 *
 * On UNFIXED code, this test is EXPECTED TO FAIL — failure confirms the bug exists.
 *
 * **Validates: Requirements 1.1, 1.2**
 */

const fs = require('fs');
const path = require('path');

const INDEX_HTML_PATH = path.join(__dirname, '..', 'index.html');

function extractTileLayerUrl(htmlContent) {
  // Match L.tileLayer('...') call and extract the URL template
  const regex = /L\.tileLayer\(\s*['"]([^'"]+)['"]/;
  const match = htmlContent.match(regex);
  return match ? match[1] : null;
}

function runTests() {
  let passed = 0;
  let failed = 0;
  const failures = [];

  function assert(condition, message) {
    if (condition) {
      passed++;
      console.log(`  ✓ ${message}`);
    } else {
      failed++;
      console.log(`  ✗ ${message}`);
      failures.push(message);
    }
  }

  console.log('Bug Condition Exploration Test');
  console.log('==============================\n');

  // Read the index.html file
  const htmlContent = fs.readFileSync(INDEX_HTML_PATH, 'utf-8');

  // Extract the tile layer URL
  const tileUrl = extractTileLayerUrl(htmlContent);

  console.log(`Detected tile URL: ${tileUrl}\n`);

  assert(tileUrl !== null, 'L.tileLayer() call found in index.html');

  // Property 1: The tile URL should NOT use openstreetmap.org
  // (On unfixed code, this WILL FAIL — confirming the bug)
  assert(
    tileUrl && !tileUrl.includes('tile.openstreetmap.org'),
    'Tile URL does NOT contain tile.openstreetmap.org (Referer-requiring provider)'
  );

  // Property 1 (corollary): The tile URL SHOULD use a Referer-agnostic provider
  // (On unfixed code, this WILL FAIL — confirming the bug)
  assert(
    tileUrl && tileUrl.includes('basemaps.cartocdn.com'),
    'Tile URL uses basemaps.cartocdn.com (Referer-agnostic provider)'
  );

  console.log(`\nResults: ${passed} passed, ${failed} failed`);

  if (failed > 0) {
    console.log('\nCounterexample(s) proving the bug exists:');
    failures.forEach(f => console.log(`  - ${f}`));
    console.log(`\nBug confirmed: Tile URL "${tileUrl}" uses openstreetmap.org which requires Referer header, incompatible with file:// protocol.`);
    process.exit(1);
  } else {
    console.log('\nAll assertions passed — bug has been fixed.');
    process.exit(0);
  }
}

runTests();
