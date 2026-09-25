const fs = require('fs'), vm = require('vm')
const p = process.argv[2]
const s = fs.readFileSync(p, 'utf8').replace('export const meta', 'const meta')
new vm.Script('(async () => {\n' + s + '\n})()', { filename: p })
console.log('parsed ' + p)
