import sys,csv,re,collections,zlib
sys.path.insert(0,'../spellids-scripts'); import gen
I=int; names,cls,out,rune,line,attr=gen.build('71542')
LO="deDE ruRU esES esMX frFR koKR ptBR zhCN zhTW".split()
N=[{I(r['ID']):r['Name_lang'] for r in csv.DictReader(open(f'{l}/SpellName.csv',encoding='utf8'))} for l in LO]
T=0;extra=0;lists={}
for c in cls:
    seen=set();ids=[]
    for k in('class','talent','mask0','pet'):
        for s in sorted(out[c][k]):
            keys={('en',names[s])}|{(l,n.get(s,names[s]).lower()) for l,n in zip(LO,N)}
            if not keys<=seen: ids.append(s); seen|=keys
    lists[c]=sorted(ids); e=len({names[s] for s in ids}); T+=len(ids); extra+=len(ids)-e
    print(cls[c],len(ids),'names',e,'bytes',len('{'+','.join(map(str,sorted(ids)))+'}'))
lua='local _, ns = ...\nns.ClassSpells = {\n'+''.join(f"[{c}]={{{','.join(map(str,lists[c]))}}},\n" for c in cls)+'}\n'
print('total',T,'extra',extra,'bytes',len(lua),'zlib',len(zlib.compress(lua.encode(),9))); open('ClassSpells.allLocales.lua','w').write(lua)
A=set().union(*[set().union(*o.values()) for o in out.values()]); an={names[i] for i in A}
for f in('QuestSpells','WarlockTomes'):
    t=re.sub(r'--.*','',open(f'repos/fusionpit_WhatsTraining/Classes/Camelot/{f}.lua').read())
    ids={I(x) for x in re.findall(r'\bid\s*=\s*(\d+)|\[(\d+)\]\s*=',t) for x in x if x}
    print(f,len(ids),'not found by name',[(i,names.get(i),hex(attr.get(i,0)&0xc0)) for i in sorted(ids) if names.get(i) not in an])
# proc-like picks: no learn level
lv={I(r['SpellID']):I(r['SpellLevel']) for r in csv.DictReader(open('71542/SpellLevels.csv'))}
print('level 0/none picks in mask0', [names[s] for c in cls for s in sorted(out[c]['mask0']) if lv.get(s,0)==0])
