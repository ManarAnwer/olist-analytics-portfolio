"""Build a notebook from a .py file with "# %%" (code) and "# %% [md]" (markdown) cells, then execute it.
Usage (from notebooks/): python ../scripts/build_notebook.py 02_cohort_retention.py 02_cohort_retention.ipynb .
"""
import sys, nbformat
from nbclient import NotebookClient
src, out = sys.argv[1], sys.argv[2]
cells, cur, kind = [], [], 'code'
def flush():
    if cur:
        txt = '\n'.join(cur).strip('\n')
        if kind == 'md':
            txt = '\n'.join(l[2:] if l.startswith('# ') else l.lstrip('#') for l in txt.split('\n'))
            cells.append(nbformat.v4.new_markdown_cell(txt))
        elif txt: cells.append(nbformat.v4.new_code_cell(txt))
for line in open(src).read().split('\n'):
    if line.startswith('# %%'):
        flush(); cur = []; kind = 'md' if '[md]' in line else 'code'
    else: cur.append(line)
flush()
nb = nbformat.v4.new_notebook(cells=cells)
nb.metadata['kernelspec'] = {'name': 'python3', 'display_name': 'Python 3', 'language': 'python'}
NotebookClient(nb, timeout=600, kernel_name='python3', resources={'metadata': {'path': sys.argv[3]}}).execute()
nbformat.write(nb, out)
print('ok', out)
