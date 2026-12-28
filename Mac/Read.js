function run(args) {
  const cmd=args[0], rows=[]
  if(cmd==='mail'){
    const mail=Application('Mail'), boxes=[mail.inbox()]
    for(const inbox of boxes){
      const messages=inbox.messages
      const length=Math.min(messages.length,500)
      for(let i=0;i<length;i++){
        try {
          const m=messages[i], h=m.allHeaders().replace(/\r?\n[ \t]+/g,' ')
          const header=h.match(/^List-Unsubscribe:\s*([^\r\n]+)/im)
          const sender=m.sender(), subject=m.subject()||''
          if(!header && !/^List-ID:|^Precedence:\s*(bulk|list)/im.test(h) && !/newsletter|news[- ]?letter|digest|rundbrief/i.test(sender+' '+subject)) continue
          const links=header ? (header[1].match(/(?:https:\/\/|mailto:)[^<>\s]+/gi)||[]) : []
          if (!links.length) {
            const source=m.source().slice(0,600000).replace(/=\r?\n/g,'').replace(/=3D/gi,'=')
            const a=source.match(/<a\b[^>]*href=["'](https:\/\/[^"'\s]+)["'][^>]*>[^<]{0,80}(?:abmelden|unsubscribe|abbestellen)/i)
            if (a) links.push(a[1].replace(/&amp;/gi,'&'))
          }
          const address=(sender.match(/<([^>]+)>/)||[null,sender])[1]
          rows.push({id:address.toLowerCase(),title:sender,body:subject,date:m.dateReceived().toISOString(),links:links,count:1,flags:[]})
        } catch(e) { if(String(e).indexOf('-1743')>=0) throw e }
      }
    }
  } else {
    const notes=Application('Notes'), list=notes.notes
    const length=cmd==='delete' ? 1 : list.length
    for(let i=0;i<length;i++){
      const n=cmd==='delete' ? list.byId(args[1]) : list[i]
      try {
        if(cmd==='delete' && n.id()!==args[1]) continue
        if(n.passwordProtected() || n.shared() || n.container().shared() || /^(recently deleted|zuletzt gelöscht)$/i.test(n.container().name())) continue
        const title=n.name()||'',body=n.plaintext()||'',date=n.modificationDate().toISOString()
        const flags=n.attachments.length ? ['Anhang'] : []
        if(cmd==='delete'){
          if(date!==args[2] || flags.length || n.id()!==args[1]) throw Error('Notiz geändert oder mit Anhang.')
          notes.delete(n)
          return '[]'
        }
        rows.push({id:n.id(),title:title,body:body,date:date,flags:flags,links:[],count:1})
      }catch(e){if(cmd==='delete'||String(e).indexOf('-1743')>=0)throw e}
    }
    if(cmd==='delete') throw Error('Notiz nicht mehr verfügbar.')
  }
  return JSON.stringify(rows)
}
