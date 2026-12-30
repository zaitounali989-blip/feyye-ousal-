"""Wein l la2i7a "men" aw "ila": fo2 aw ta7et zerr l 3aks."""
import re, sys
n = [tuple(map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x).groups()))
     for x in re.findall(r'<node [^>]*>', open('u.xml', encoding='utf8').read()) if 'اعكس الطريق' in x][0]
print(620, (n[1] + n[3]) // 2 + (-85 if sys.argv[1] == 'from' else 85))
