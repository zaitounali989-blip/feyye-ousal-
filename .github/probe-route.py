import json,urllib.request,urllib.parse
q={'locations':[{'lat':33.872,'lon':35.4955},{'lat':33.896,'lon':35.482}],'costing':'auto','alternates':1,'directions_type':'maneuvers'}
r=urllib.request.Request('https://valhalla1.openstreetmap.de/route?json='+urllib.parse.quote(json.dumps(q)),headers={'user-agent':'FeyyeOusal/0.19 (+https://github.com/zaitounali989-blip/feyye-ousal-)'})
d=json.load(urllib.request.urlopen(r)); l=d['trip']['legs'][0]
print('P>',len(l['shape'])); 
for m in l['maneuvers']: print('P>',json.dumps({k:v for k,v in m.items() if k not in('instruction',)},ensure_ascii=False)[:330])
for p in('wakelock_plus','flutter_tts','maplibre_gl','geolocator'): print('P>',p,json.load(urllib.request.urlopen('https://pub.dev/api/packages/'+p))['latest']['version'])
