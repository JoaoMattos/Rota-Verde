/**
 * Preservation Property Tests
 *
 * Property 2: Preservation — Configuração e Comportamento do Mapa Inalterados
 *
 * These tests verify that map configuration and behavior that must NOT change
 * after the bugfix are present in the code. They establish a baseline on the
 * unfixed code and must continue passing after the fix.
 *
 * **Validates: Requirements 3.1, 3.2, 3.3, 3.4, 3.5**
 */

const fs = require('fs');
const path = require('path');

const INDEX_HTML_PATH = path.join(__dirname, '..', 'index.html');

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

  console.log('Preservation Property Tests');
  console.log('===========================\n');

  // Read the index.html file
  const htmlContent = fs.readFileSync(INDEX_HTML_PATH, 'utf-8');

  // --- Requirement 3.1: Map center coordinates and zoom level ---
  console.log('Requirement 3.1: Map center and zoom level');

  const setViewRegex = /\.setView\(\s*\[\s*-19\.9167\s*,\s*-43\.9345\s*\]\s*,\s*12\s*\)/;
  assert(
    setViewRegex.test(htmlContent),
    'Map center coordinates [-19.9167, -43.9345] and zoom level 12 are present in setView()'
  );

  // --- Requirement 3.2: Zoom controls positioned at topleft ---
  console.log('\nRequirement 3.2: Zoom controls position');

  const zoomControlRegex = /L\.control\.zoom\(\s*\{\s*position\s*:\s*['"]topleft['"]\s*\}\s*\)/;
  assert(
    zoomControlRegex.test(htmlContent),
    'Zoom controls are positioned at topleft via L.control.zoom({ position: \'topleft\' })'
  );

  // --- Requirement 3.3: Marker creation logic for pending collections ---
  console.log('\nRequirement 3.3: Marker creation for pending collections');

  const filterPendenteRegex = /coletas\.filter\(\s*c\s*=>\s*c\.status\.toLowerCase\(\)\s*===\s*['"]pendente['"]\s*\)/;
  assert(
    filterPendenteRegex.test(htmlContent),
    'Pending collection filter logic exists (coletas.filter with status pendente)'
  );

  const markerLatLngCheckRegex = /if\s*\(\s*coleta\.latitude\s*&&\s*coleta\.longitude\s*\)/;
  assert(
    markerLatLngCheckRegex.test(htmlContent),
    'Marker creation checks for valid latitude and longitude'
  );

  const popupContentRegex = /popupContent\s*=\s*`/;
  assert(
    popupContentRegex.test(htmlContent),
    'Popup content template is defined for markers'
  );

  // --- Requirement 3.4: Layer management logic (eachLayer) ---
  console.log('\nRequirement 3.4: Layer management logic');

  const eachLayerRegex = /mapRef\.current\.eachLayer\(\s*layer\s*=>\s*\{/;
  assert(
    eachLayerRegex.test(htmlContent),
    'mapRef.current.eachLayer layer management logic exists'
  );

  const removeMarkerRegex = /layer\s+instanceof\s+L\.Marker.*mapRef\.current\.removeLayer\(\s*layer\s*\)/;
  assert(
    removeMarkerRegex.test(htmlContent),
    'Marker removal logic (instanceof L.Marker + removeLayer) exists'
  );

  // --- Requirement 3.5: Map initialization with zoomControl disabled ---
  console.log('\nRequirement 3.5: Map initialization');

  const mapInitRegex = /L\.map\(\s*mapContainerRef\.current\s*,\s*\{\s*zoomControl\s*:\s*false\s*\}\s*\)/;
  assert(
    mapInitRegex.test(htmlContent),
    'Map initialized with L.map(mapContainerRef.current, { zoomControl: false })'
  );

  // --- Summary ---
  console.log(`\n${'='.repeat(40)}`);
  console.log(`Results: ${passed} passed, ${failed} failed`);

  if (failed > 0) {
    console.log('\nFailed assertions:');
    failures.forEach(f => console.log(`  - ${f}`));
    process.exit(1);
  } else {
    console.log('\nAll preservation properties verified — baseline established.');
    process.exit(0);
  }
}

runTests();
