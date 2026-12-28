const assert = require("node:assert/strict")
const fs = require("node:fs")
const vm = require("node:vm")
const when = new Date("2026-03-01T10:00:00Z")
const message = (header, subject, html="") => ({
  allHeaders:()=>header, sender:()=>"Example <news@example.org>",
  subject:()=>subject, dateReceived:()=>when,source:()=>html
})
const mail = {inbox:()=>({messages:[
  message("List-Unsubscribe: <mailto:leave@example.org>,\r\n <https://example.org/out>","Angebote"),
  message("", "Newsletter 5",'<a href="https://example.org/unsubscribe">Abmelden</a>'),
  message("", "Persönliche Nachricht"),
  message("List-ID: news", "Test",'<a href="javascript:alert(1)">Unsubscribe</a>')
]})}
const note=(id,change={})=>({
  id:()=>id,name:()=>id,plaintext:()=>"Test",modificationDate:()=>when,
  passwordProtected:()=>false,shared:()=>false,attachments:[],
  container:()=>({shared:()=>false,name:()=>"Notizen"}),...change
})
let removed=[]
const notes = {notes:[note("ok"),note("secret",{passwordProtected:()=>true}),
  note("shared",{shared:()=>true}),note("attachment",{attachments:[1]}),
  note("folder",{container:()=>({shared:()=>true})})], delete:n=>removed.push(n.id())}
notes.notes.byId=id=>notes.notes.find(n=>n.id()===id)
const ctx={Application:name=>name==="Notes"?notes:mail}
vm.runInNewContext(fs.readFileSync("Mac/Read.js","utf8"),ctx)
const rows=JSON.parse(ctx.run(["mail"]))
assert.equal(rows.length,3)
assert.deepEqual(rows[0].links,["mailto:leave@example.org","https://example.org/out"])
assert.deepEqual(rows[1].links,["https://example.org/unsubscribe"])
assert.deepEqual(rows[2].links,[])
assert.deepEqual(JSON.parse(ctx.run(["notes"])).map(n=>n.id),["ok","attachment"])
for (const id of ["secret","shared","attachment","folder"]) assert.throws(()=>ctx.run(["delete",id,when.toISOString()]))
assert.throws(()=>ctx.run(["delete","ok","2025-01-01"]))
assert.deepEqual(removed,[])
ctx.run(["delete","ok",when.toISOString()])
assert.deepEqual(removed,["ok"])
console.log("Newsletter and Notes tests passed")
