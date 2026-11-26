// Parse the OpenStep project and verify references without requiring Xcode.
// This does not compile Swift, storyboards, or the Core Data model.
const fs = require('fs');
const path = require('path');
const assert = require('assert/strict');
const root = path.resolve(__dirname,'..');
const src = fs.readFileSync(path.join(root,'StudentOrganizer.xcodeproj/project.pbxproj'),'utf8');
const pattern = /\s+|\/\/[^\n]*|\/\*[\s\S]*?\*\/|"(?:\\.|[^"\\])*"|[{}=;(),]|[^\s{}=;(),]+/gy;
let match, tokens=[], consumed=0;
while((match=pattern.exec(src))) {
  consumed=pattern.lastIndex;
  if(!/^\s|^\/\//.test(match[0]) && !match[0].startsWith('/*')) tokens.push(match[0]);
}
assert.equal(consumed,src.length,'Tokenizer consumed entire project');
let i=0;
function take(t) { assert.equal(tokens[i++],t); }
function parse() {
  const token=tokens[i++];
  if(token==='{') {
    let obj={};
    while(tokens[i]!=='}') { const k=val(tokens[i++]); take('='); assert(!Object.hasOwn(obj,k),'Duplicate key '+k); obj[k]=parse(); take(';'); }
    take('}');return obj;
  }
  if(token==='(') {
    let list=[];
    while(tokens[i]!==')') { list.push(parse()); if(tokens[i]!==')') take(','); }
    take(')');return list;
  }
  assert(token!==undefined,'Unexpected end of project'); return val(token);
}
function val(t) { return t.startsWith('"') ? JSON.parse(t) : t; }
const project=parse();
assert.equal(i,tokens.length);
const objects=project.objects;
assert.equal(objects[project.rootObject].isa,'PBXProject');
const refs=['fileRef','buildConfigurationList','mainGroup','productRefGroup','productReference','currentVersion'];
const arrays=['children','buildPhases','targets','buildConfigurations','files'];
for(const [id,o] of Object.entries(objects)) {
  for(const k of refs) if(o[k]) assert(objects[o[k]],`${id}.${k} points to missing object`);
  for(const k of arrays) for(const ref of o[k]||[]) assert(objects[ref],`${id}.${k}: missing object ${ref}`);
}
function checkFiles(id,dir) {
  const o=objects[id];
  if(o.isa==='PBXGroup') {
    const base=o.path ? path.join(dir,o.path) : dir;
    for(const child of o.children) checkFiles(child,base);
  } else if(o.isa==='PBXVariantGroup') {
    for(const child of o.children) checkFiles(child,dir);
  } else if(o.isa==='XCVersionGroup') {
    for(const child of o.children) checkFiles(child,path.join(dir,o.path));
  } else if(o.isa==='PBXFileReference' && o.sourceTree!=='BUILT_PRODUCTS_DIR') {
    assert(fs.existsSync(path.join(dir,o.path)),`Missing project file: ${o.path}`);
  }
}
checkFiles(objects[project.rootObject].mainGroup,root);
const target=Object.values(objects).find(o=>o.isa==='PBXNativeTarget');
assert(target);
const phases=target.buildPhases.map(id=>objects[id]);
const sourcePhase=phases.find(p=>p.isa==='PBXSourcesBuildPhase');
assert.equal(sourcePhase.files.length,12,'11 Swift files plus model');
for(const config of objects[target.buildConfigurationList].buildConfigurations) {
  const s=objects[config].buildSettings;
  assert.equal(s.TARGETED_DEVICE_FAMILY,'1');
  assert.equal(s.SWIFT_VERSION,'5.0');
  assert.equal(s.INFOPLIST_FILE,'StudentOrganizer/Info.plist');
}
console.log(`PASS: OpenStep syntax, ${Object.keys(objects).length} object definitions, all object/file references, source membership, and target configuration.`);
console.log('NOT RUN: Apple compilers, Interface Builder compiler, simulator, or physical device.');
