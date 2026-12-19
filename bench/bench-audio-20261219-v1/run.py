from pathlib import Path
import subprocess,csv,sys
p=Path('build/rx_history').resolve();d=Path(__file__).resolve().parent
def run(name,*args):
 r=subprocess.run(['/opt/Xilinx/2025.2/Vivado/bin/vivado','-mode','batch','-nojournal','-log',str(d/(name+'.log')),'-source',str(d/(name+'.tcl')),*args],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True);print(r.returncode,r.stdout[-650:]);r.check_returncode()
if len(sys.argv)==1:run('make')
run('capture','-tclargs','load' if len(sys.argv)==1 else 'read','18',d.name+'sample')
print('packets good bad overflow samples silent gaps resets unlocks starts short')
last=[0]*11
for i in range(18):
 rows=list(csv.reader((p/f'{d.name}sample{i}.csv').open()))[2:];h=rows[0][3].zfill(44);x=[int(h[j:j+4],16) for j in range(0,44,4)];print(i,rows[0][4][-1],rows[0][6],[(a-b)%65536 for a,b in zip(x,last)]);last=x
