const fs = require("node:fs");
const path = require("node:path");
const sass = require("sass");
const postcss = require("postcss");
const ts = require("typescript");
const root = process.argv[2];
const file = name => path.join(root, name);
const sheet = sass.compile(file("styles/main.scss"), {logger: sass.Logger.silent});
const styles = [];
postcss.parse(sheet.css).walkRules(rule => {
    const properties = {};
    for (const item of rule.nodes) {
        if (item.type === "decl") properties[item.prop] = item.value;
    }
    for (const selector of rule.selectors) {
        if (/^[.#]?[\w-]+(?:[.#][\w-]+)*$/.test(selector)) {
            const specificity = (selector.match(/#/g) || []).length * 100 +
                (selector.match(/\./g) || []).length * 10 + Number(!/^[.#]/.test(selector));
            styles.push({selector, specificity, properties});
        }
    }
});
styles.sort((a,b) => a.specificity - b.specificity);
const source = fs.readFileSync(file("scripts/pages/loading-screen.ts"), "utf8");
const options = {
    target: ts.ScriptTarget.ES2020,
    module: ts.ModuleKind.CommonJS,
    experimentalDecorators: true,
    removeComments: true
};
const compiled = ts.transpileModule(source, {compilerOptions: options, reportDiagnostics: true});
if (compiled.diagnostics.length) throw Error("Loading screen transpilation failed");
process.stdout.write(JSON.stringify({styles, handler: compiled.outputText}));
