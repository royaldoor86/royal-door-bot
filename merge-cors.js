// Script to merge CORS rules
const fs = require('fs');

// Read current CORS rules
let currentRules = [];
try {
  const currentData = fs.readFileSync('current-cors.json', 'utf8');
  currentRules = JSON.parse(currentData);
} catch (e) {
  console.log('No current CORS rules found, using new rules only');
}

// Read new CORS rules
const newRules = JSON.parse(fs.readFileSync('cors.json', 'utf8'));

// Merge rules (avoid duplicates)
const mergedRules = [...currentRules];
const existingMethods = new Set(currentRules.map(r => r.method[0]));

newRules.forEach(rule => {
  if (!existingMethods.has(rule.method[0])) {
    mergedRules.push(rule);
  }
});

// Write merged rules
fs.writeFileSync('merged-cors.json', JSON.stringify(mergedRules, null, 2));
console.log('Merged CORS rules saved to merged-cors.json');
