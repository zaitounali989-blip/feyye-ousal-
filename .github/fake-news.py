"""Akhbar wehmiye lal tajribe: `empty` aw `closed` (3a tari2 khalde - hamra)."""
import json, sys, datetime as d
sys.stdout.reconfigure(encoding='utf8')
now = d.datetime.now(d.timezone.utc); ago = lambda m: (now + d.timedelta(minutes=m)).isoformat()
P = lambda i, n, a, o: dict(id=i, name=n, lat=a, lng=o, status='closed', area=False, source='تجربة', title='t', url='https://example.com', publishedAt=ago(14), expiresAt=ago(300))
pts = [] if sys.argv[1] == 'empty' else [P('khalde', 'خلدة', 33.7850, 35.4760), P('ouzai', 'الأوزاعي', 33.8501, 35.48513), P('ziad-rahbani', 'جسر المطار', 33.8405, 35.4942)]
print(json.dumps(dict(points=pts, alerts=[], sources=dict(t=dict(lastSuccessAt=ago(14 if pts else 0)))), ensure_ascii=False))
