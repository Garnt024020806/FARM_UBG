#!/usr/bin/gawk -f
# เฟส 3: A/B ของเกตเช็คระยะ (reachGateOn) แยกเซลล์จากบิต rch ใน cfg= ของแถว MATCH v1.49
# usage: gawk -f p3.awk stats_<จอ1>.txt stats_<จอ2>.txt ...
# -v starts="dog498765320=17:11:00;BURNING_498765320=17:10:54"  = กรอบเวลารายจอ (นับเฉพาะ 01-01)
# เซลล์: gate0 = ปิดเกต (พฤติกรรมเท่า v1.48) | gate1 = เปิดเกต
# เกณฑ์ที่ต้องอ่านคู่กัน: cut ต้องโตขึ้นเฉพาะ gate1 (แปลว่าเกตข้ามหมัดจริง) แล้ว land%/air ต่อแมทถึงมีความหมาย
# ถ้า cut เท่ากันสองเซลล์ = เกตไม่เคยทำงาน ไม่ใช่ผลว่า "เปิดแล้วไม่ช่วย"
function pv(line, key,  v){ if(match(line, "(^| )" key " -?[0-9.]+")){ v=substr(line,RSTART,RLENGTH); gsub(/[^0-9.-]/,"",v); return v+0 } return "" }
function pairv(line, key, which,  t){ if(match(line, "(^| )" key " [0-9]+/[0-9]+")){ t=substr(line,RSTART,RLENGTH)
    sub(/^[^ ]* /,"",t); sub(/^[^ ]* /,"",t); split(t,q,"/"); return (which==1? q[1]+0 : q[2]+0) } return "" }
function bitv(line, key,  v){ if(match(line, key "[01]")){ v=substr(line,RSTART,RLENGTH); return substr(v,length(v),1)+0 } return -1 }
BEGIN{ if(starts!=""){ ns=split(starts,PARTS,";"); for(i=1;i<=ns;i++){ if(PARTS[i] ~ /=/){ eq=index(PARTS[i],"="); ST[substr(PARTS[i],1,eq-1)]=substr(PARTS[i],eq+1) } } } }
# Wilson 95% CI ของ win rate = W/(W+L)
function wlo(w,n,  z,p,den){ if(n==0) return 0; z=1.96; p=w/n; den=(1+z*z/n); return (p + z*z/(2*n) - z*sqrt((p*(1-p)+z*z/(4*n))/n))/den }
function whi(w,n,  z,p,den){ if(n==0) return 0; z=1.96; p=w/n; den=(1+z*z/n); return (p + z*z/(2*n) + z*sqrt((p*(1-p)+z*z/(4*n))/n))/den }
{ line=$0
  if(line !~ /MATCH/ || line !~ /v1\.49/) next
  scr=FILENAME; sub(/^.*stats_/,"",scr); sub(/\.txt$/,"",scr)
  if(scr in ST){ if(substr(line,1,5) != "01-01") next; if(substr(line,7,8) < ST[scr]) { skipWin++; next } }
  if(match(line,/rng[0-9.]+/)){ rng=substr(line,RSTART+3,RLENGTH-3)+0 } else { rng=0 }
  if(rng!=5) { skipRng++; next }
  if(!match(line,/score -?[0-9]+-[0-9]+/)) { skipNoScore++; next }
  s=substr(line,RSTART+6,RLENGTH-6); split(s,a,"-")
  if(a[1]==""||a[2]=="") { skipNoScore++; next }
  rch=bitv(line,"rch"); mx=bitv(line,"mx"); p1=bitv(line,"p1"); dp=bitv(line,"dp")
  if(rch<0) { skipNoBits++; next }
  if(mx==1 || p1==1 || dp==1) { skipDirty++; next }
  cell = (rch==1) ? "gate1" : "gate0"
  seenScr[scr]++
  if(a[1]+0==a[2]+0) { res[cell,"D"]++; n[cell]++; next }
  res[cell,(a[1]+0>a[2]+0)?"W":"L"]++; n[cell]++; kd[cell]+=a[1]-a[2]
  if(match(line,/\| [0-9]+s/)) dur[cell]+=substr(line,RSTART+2,RLENGTH-3)+0; dn[cell]++
  if(match(line,/T[0-9]+\/L[0-9]+\/P[0-9]+/)){ tp=substr(line,RSTART,RLENGTH); gsub("[^0-9/]","",tp); split(tp,tq,"/")
    T[cell]+=tq[1]; L[cell]+=tq[2]; P[cell]+=tq[3] }
  v=pv(line,"fire");   if(v!="") fire[cell]+=v
  v=pv(line,"cut");    if(v!="") cut[cell]+=v
  v=pv(line,"thr");    if(v!="") thr[cell]+=v
  v=pv(line,"hvy");    if(v!="") hvy[cell]+=v
  v=pv(line,"tradeP"); if(v!="") trd[cell]+=v
  v=pv(line,"adr");    if(v!="") adr[cell]+=v
  v=pv(line,"stunP");  if(v!="") stp[cell]+=v
  v=pairv(line,"m1",1);  if(v!="") m1t[cell]+=v
  v=pairv(line,"m1",2);  if(v!="") m1l[cell]+=v
  v=pairv(line,"m2",1);  if(v!="") m2t[cell]+=v
  v=pairv(line,"m2",2);  if(v!="") m2l[cell]+=v
  v=pairv(line,"fn",1);  if(v!="") fnt[cell]+=v
  v=pairv(line,"fn",2);  if(v!="") fnl[cell]+=v
  sc[cell]++
}
END{
  NC=split("gate0 gate1",C," ")
  printf "%-6s %5s %6s  %-16s %7s %7s %7s %7s %7s %7s %7s %7s\n","cell","n","win%","(W-L-D) CI95","dur","T","land%","P","fire","cut","tradeP","stunP"
  for(i=1;i<=NC;i++){ c=C[i]; N=n[c]+res[c,"D"]
    if(N==0){ printf "%-6s %5d  (ยังไม่มีแถวที่ใช้ได้)\n", c, 0; continue }
    w=res[c,"W"]; l=res[c,"L"]; d=res[c,"D"]; dec=w+l
    printf "%-6s %5d %5.1f%%  %2d-%2d-%2d [%4.1f-%4.1f] %7.0f %7.1f %6.1f%% %7.1f %7.1f %7.1f %7.1f %7.1f\n", c, N, (dec>0?100*w/dec:0), w, l, d, 100*wlo(w,dec), 100*whi(w,dec), (dn[c]?dur[c]/dn[c]:0), (sc[c]?T[c]/sc[c]:0), (T[c]?100*L[c]/T[c]:0), (sc[c]?P[c]/sc[c]:0), (sc[c]?fire[c]/sc[c]:0), (sc[c]?cut[c]/sc[c]:0), (sc[c]?trd[c]/sc[c]:0), (sc[c]?stp[c]/sc[c]:0) }
  printf "\n%-6s %7s %11s %11s %11s %10s %7s %7s\n","cell","KD/match","m1t/l","m2t/l","fnt/l","air/match","thr","hvy"
  for(i=1;i<=NC;i++){ c=C[i]; if(sc[c]==0) continue
    printf "%-6s %8.2f %5d/%-5d %5d/%-5d %5d/%-5d %10.1f %7.1f %7.1f\n", c, kd[c]/n[c], m1t[c], m1l[c], m2t[c], m2l[c], fnt[c], fnl[c], (sc[c]?(T[c]-L[c])/sc[c]:0), thr[c]/sc[c], hvy[c]/sc[c] }
  # z test สองสัดส่วน: gate1 vs gate0 (win เทียบแพ้เท่านั้น ไม่นับเสมอ)
  w1=res["gate1","W"]; l1=res["gate1","L"]; w0=res["gate0","W"]; l0=res["gate0","L"]
  if(w1+l1>0 && w0+l0>0){
    pp=(w1+l1>0)? (w1+w0)/(w1+l1+w0+l0) : 0
    se=sqrt(pp*(1-pp)*(1/(w1+l1)+1/(w0+l0)))
    if(se>0) printf "\ngate1 win=%.3f (n=%d) vs gate0 win=%.3f (n=%d)  z=%.2f  (|z|<1.96 = ยังแยกกันไม่ออก)\n", w1/(w1+l1), w1+l1, w0/(w0+l0), w0+l0, ((w1/(w1+l1))-(w0/(w0+l0)))/se
  }
  printf "\nข้ามไป: rng!=5.0 = %d | ไม่มี score = %d | ไม่มีบิต rch = %d | มี mx/p1/dp ปน = %d | นอกกรอบเวลารายจอ = %d\n", skipRng, skipNoScore, skipNoBits, skipDirty, skipWin
  PROCINFO["sorted_in"]="@ind_str_asc"
  for(s in seenScr) printf "  แถวที่ใช้ได้ %s = %d\n", s, seenScr[s]
}
