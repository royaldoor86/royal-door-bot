const fs = require('fs');
const path = require('path');

const sourceDir = path.join(__dirname, '..', 'web');
const targetDir = path.join(__dirname, '..', 'build', 'web');

fs.mkdirSync(targetDir, {recursive: true});
for (const fileName of ['privacy-policy.html', 'delete-account.html']) {
  fs.copyFileSync(path.join(sourceDir, fileName), path.join(targetDir, fileName));
}
