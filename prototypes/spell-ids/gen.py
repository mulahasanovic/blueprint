import csv,sys,collections,re,glob,zlib,json
I=int
def build(d):
    L=lambda t:list(csv.DictReader(open(f'{d}/{t}.csv',encoding='utf8',newline='')))
    names={I(r['ID']):r['Name_lang'] for r in L('SpellName')}
    attr={I(r['SpellID']):I(r['Attributes_0']) for r in L('SpellMisc') if r['DifficultyID']=='0'}
    castable=lambda s: s in names and not attr.get(s,0)&0xC0     # 0x40 passive, 0x80 hidden
    cls={I(r['ID']):r['Name_lang'] for r in L('ChrClasses')}; bit={1<<(c-1):c for c in cls}
    sl={I(r['ID']):r for r in L('SkillLine')}
    m=collections.defaultdict(set)
    for r in L('SkillRaceClassInfo'): m[I(r['SkillID'])].add(I(r['ClassMask']))
    line={k:bit[next(iter(v))] for k,v in m.items() if len(v)==1 and next(iter(v)) in bit and k in sl and (sl[k]['CategoryID']=='7' or k in(40,633,3012))}
    WL={188,189,204,205,206,207,2887}
    out=collections.defaultdict(lambda:collections.defaultdict(set)); rune=collections.defaultdict(set)
    for r in L('SkillLineAbility'):
        s,k,cm,a=I(r['Spell']),I(r['SkillLine']),I(r['ClassMask']),r['AcquireMethod']
        if not castable(s) or k not in sl: continue
        n=sl[k]['DisplayName_lang']
        if n.startswith('Pet - '): out[9 if k in WL else 3]['pet'].add(s)
        elif k in line and k!=2851:
            if a=='3': rune[line[k]].add(s)
            else: out[line[k]]['class' if cm else 'mask0'].add(s)
    tree={I(r['TraitTreeID']):line[I(r['SkillLineID'])] for r in L('SkillLineXTraitTree')}
    node={I(r['ID']):I(r['TraitTreeID']) for r in L('TraitNode')}
    ent={I(r['ID']):I(r['TraitDefinitionID']) for r in L('TraitNodeEntry')}
    df={I(r['ID']):I(r['SpellID']) for r in L('TraitDefinition')}
    for r in L('TraitNodeXTraitNodeEntry'):
        c=tree.get(node.get(I(r['TraitNodeID']))); s=df.get(ent.get(I(r['TraitNodeEntryID'])))
        if c and s and castable(s): out[c]['talent'].add(s)
    return names,cls,out,rune,line,attr
if __name__=='__main__':
    base=sys.argv[1]; names,cls,out,rune,line,attr=build(base+'/71542'); n2,_,o2,_,_,_=build(base+'/71139')
    print('lines',len(line))
    ORDER=['class','talent','mask0','pet']
    def pick(o,nm):
        d={}
        for k in ORDER:
            for s in sorted(o[k]): d.setdefault(nm[s],s)
        return d
    P={c:pick(out[c],names) for c in cls}; Q={c:pick(o2[c],n2) for c in cls}
    wt=base+'/repos/fusionpit_WhatsTraining/Classes/Camelot/'
    tot=0; lists={}
    for c in cls:
        allids=set().union(*out[c].values()); d=P[c]
        src=open(wt+cls[c]+'.lua').read(); src=re.sub(r'--.*','',src)
        ids={I(x) for x in re.findall(r'\bid\s*=\s*(\d+)',src)}|{I(y) for g in re.findall(r'^local \w+ = \{([\d, ]+)\}',src,re.M) for y in re.findall(r'\d+',g)}
        wn={names.get(i) for i in ids}
        lists[c]=sorted(d.values()); s='{'+','.join(map(str,lists[c]))+'}'
        print(f"## {cls[c]} {c}: ids {len(allids)} names {len(d)} bytes {len(s)} | "+' '.join(f'{k}={len(out[c][k])}/{len({names[x] for x in out[c][k]})}' for k in ORDER),'| runes dropped',len(rune[c]))
        print('   WT ids',len(ids),'notInDB',sorted(i for i in ids if i not in names),'ids covered',len(ids&allids),'names',len(wn-{None}),'missing:',[(x,[i for i in ids if names.get(i)==x][:2],[hex(attr.get(i,0)&0xC0) for i in ids if names.get(i)==x][:1]) for x in sorted(wn-{None}-set(d))])
        print('   ours not in WT:',sorted(set(d)-wn-{names[x] for x in out[c]['pet']}))
        print('   rune names not otherwise in list:',len({names[x] for x in rune[c]}-set(d)),sorted({names[x] for x in rune[c]}-set(d))[:6])
        print('   vs 71139 +',sorted(set(d)-set(Q[c])),'-',sorted(set(Q[c])-set(d)))
        tot+=len(d)
    own=collections.defaultdict(list)
    for c in cls:
        for n in P[c]: own[n].append(cls[c])
    print('total',tot,'uniq',len(own),'shared',{n:v for n,v in own.items() if len(v)>1})
    lua='local _, ns = ...\nns.ClassSpells = {\n'+''.join(f"[{c}]={{{','.join(map(str,lists[c]))}}},\n" for c in cls)+'}\n'
    print('file bytes',len(lua),'zlib',len(zlib.compress(lua.encode(),9)))
    open(base+'/ClassSpells.sample.lua','w').write(lua)
    known={1752:4,2098:4,3044:3,403:7,19750:2,1464:1,2060:5,116:8,133:8,12294:1,585:5,5176:11}
    print('known',{names[k]:(k in set().union(*out[c].values()),P[c].get(names[k])) for k,c in known.items()}, 'retail absent',185358 not in names,188196 not in names)
    for l in("deDE","ruRU","esES","esMX","frFR","itIT","koKR","ptBR","zhCN","zhTW"):
        N={I(r['ID']):r['Name_lang'] for r in csv.DictReader(open(f'{base}/{l}/SpellName.csv',encoding='utf8'))}
        bad=[]
        for c in cls:
            g=collections.defaultdict(set)
            for s in set().union(*out[c].values()): g[names[s]].add(N.get(s))
            bad+=[(cls[c],n,v) for n,v in g.items() if len(v)>1]
        print(l,'groups split',len(bad),bad[:12])
