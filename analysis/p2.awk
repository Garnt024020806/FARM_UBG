#!/usr/bin/gawk -f
# เฟส 2: แยกแถวตามบิต cfg (ไม่พึ่ง log supervisor) แล้วคิด win-rate ตาม scoreline
# usage: gawk -f p2.awk stats_DARK.txt stats_lion.txt ...   (ชื่อจออ่านจาก FILENAME)
# -v starts="DARK_TOILET498765320=02:46:50;lion007991=02:51:43"  = เอาเฉพาะแถวเฟส 2 ของแต่ละจอ (01-01 เท่านั้น)
# -v p2from="01-01 02:46:00" = กรอบเวลาเดียวทุกจอ (ใช้คร่าวๆ ตอนยังไม่ได้จดเวลา swap รายจอ)
# เซลล์: base = ปิดหมด | mix = mx1 เท่านั้น | pdM1 = p11 เท่านั้น | allOn = mx1+p11 (เฟส 1 arm B)
# ระวัง: แถว arm A ของเฟส 1 กับเซลล์ base ของเฟส 2 บิตเหมือนกันเป๊ะ = แยกด้วยเวลาเท่านั้น
function pv(line, key,  v){ if(match(line, "(^| )" key " -?[0-9.]+")){ v=substr(line,RSTART,RLENGTH); gsub(/[^0-9.-]/,"",v); return v+0 } return "" }
function pairv(line, key, which,  t){ if(match(line, "(^| )" key " [0-9]+/[0-9]+")){ t=substr(line,RSTART,RLENGTH)
    sub(/^[^ ]* /,"",t); sub(/^[^ ]* /,"",t); split(t,q,"/"); return (which==1? q[1]+0 : q[2]+0) } return "" }
function bitv(line, key,  v){ if(match(line, key "[01]")){ v=substr(line,RSTART,RLENGTH); return substr(v,length(v),1)+0 } return -1 }
BEGIN{ if(starts!=""){ ns=split(starts,PARTS,";"); for(i=1;i<=ns;i++){ if(PARTS[i] ~ /=/){ eq=index(PARTS[i],"="); ST[substr(PARTS[i],1,eq-1)]=substr(PARTS[i],eq+1) } } } }
# Wilson 95% lower/upper สำหรับ win rate = W/(W+L) (n=0 -> ทั้งคู่ 0)
function wlo(w,n,  z,p,den){ if(n==0) return 0; z=1.96; p=w/n; den=(1+z*z/n); return (p + z*z/(2*n) - z*sqrt((p*(1-p)+z*z/(4*n))/n))/den }
function whi(w,n,  z,p,den){ if(n==0) return 0; z=1.96; p=w/n; den=(1+z*z/n); return (p + z*z/(2*n) + z*sqrt((p*(1-p)+z*z/(4*n))/n))/den }
{ line=$0
  if(line !~ /MATCH/ || line !~ /v1\.48/) next
  scr=FILENAME; sub(/^.*stats_/,"",scr); sub(/\.txt$/,"",scr)
  # กรอบเวลารายจอ (เฟส 2 เริ่มไม่พร้อมกัน) — 01-01 เท่านั้น
  if(scr in ST){ if(substr(line,1,5) != "01-01") next; if(substr(line,7,8) < ST[scr]) { skipWin++; next } }
  # p2from = "01-01 02:46:00" ตั้งเมื่อต้องการเฉพาะแถวเฟส 2 (แถว 12-31 ตัดทิ้งหมด)
  if(p2from != ""){ if(substr(line,1,5) != substr(p2from,1,5)) next; if(substr(line,7,8) < substr(p2from,7,8)) next }
  if(match(line,/rng[0-9.]+/)){ rng=substr(line,RSTART+3,RLENGTH-3)+0 } else { rng=0 }
  if(rng!=5) { skipRng++; next }
  if(!match(line,/score -?[0-9]+-[0-9]+/)) { skipNoScore++; next }
  s=substr(line,RSTART+6,RLENGTH-6); split(s,a,"-")
  if(a[1]==""||a[2]=="") { skipNoScore++; next }
  mx=bitv(line,"mx"); p1=bitv(line,"p1"); dp=bitv(line,"dp"); gm=bitv(line,"gm")
  if(mx<0||p1<0) { skipNoBits++; next }
  seenScr[scr]++
  if(mx==1 && p1==1) cell="allOn"; else if(mx==1) cell="mix"; else if(p1==1) cell="pdM1"; else cell="base"
  if(a[1]+0==a[2]+0) { res[cell,"D"]++; n[cell]++; next }
  res[cell,(a[1]+0>a[2]+0)?"W":"L"]++; n[cell]++; kd[cell]+=a[1]-a[2]
  if(match(line,/\| [0-9]+s/)) dur[cell]+=substr(line,RSTART+2,RLENGTH-3)+0; dn[cell]++
  if(match(line,/T[0-9]+\/L[0-9]+\/P[0-9]+/)){ tp=substr(line,RSTART,RLENGTH); gsub("[^0-9/]","",tp); split(tp,tq,"/")
    T[cell]+=tq[1]; L[cell]+=tq[2]; P[cell]+=tq[3] }
  v=pv(line,"fire");  if(v!="") fire[cell]+=v
  v=pv(line,"cut");  if(v!="") cut[cell]+=v
  v=pv(line,"thr");  if(v!="") thr[cell]+=v
  v=pv(line,"tradeP"); if(v!="") trd[cell]+=v
  v=pv(line,"hvy");  if(v!="") hvy[cell]+=v
  v=pv(line,"adr");  if(v!="") adr[cell]+=v
  v=pairv(line,"m1",1);  if(v!="") m1t[cell]+=v
  v=pairv(line,"m1",2);  if(v!="") m1l[cell]+=v
  v=pairv(line,"m2",1);  if(v!="") m2t[cell]+=v
  v=pairv(line,"m2",2);  if(v!="") m2l[cell]+=v
  v=pairv(line,"fn",1);  if(v!="") fnt[cell]+=v
  v=pairv(line,"fn",2);  if(v!="") fnl[cell]+=v
  v=pairv(line,"dp",1);  if(v!="") dps[cell]+=v
  v=pairv(line,"dp",2);  if(v!="") dpl[cell]+=v
  sc[cell]++
}
END{
  NC=split("base mix pdM1 allOn",C," ")
  printf "%-6s %5s %6s  %-16s %7s %7s %7s %7s %7s %7s %7s\n","cell","n","win%","(W-L-D) CI95","dur","T","land%","P","fire","cut","tradeP"
  for(i=1;i<=NC;i++){ c=C[i]; N=n[c]+res[c,"D"]
    if(N==0){ printf "%-6s %5d  (ยังไม่มีแถวที่ใช้ได้)\n", c, 0; continue }
    w=res[c,"W"]; l=res[c,"L"]; d=res[c,"D"]; dec=w+l
    wr=(dec>0)? 100*w/dec : 0
    printf "%-6s %5d %5.1f%%  %2d-%2d-%2d [%4.1f-%4.1f] %7.0f %7.1f %6.1f%% %7.1f %7.1f %7.1f\n", c, N, wr, w, l, d, 100*wlo(w,dec), 100*whi(w,dec), (dn[c]?dur[c]/dn[c]:0), (sc[c]?T[c]/sc[c]:0), (T[c]?100*L[c]/T[c]:0), (sc[c]?P[c]/sc[c]:0), (sc[c]?fire[c]/sc[c]:0), (sc[c]?cut[c]/sc[c]:0), (sc[c]?trd[c]/sc[c]:0) }
  printf "%-6s %5s %6s  %-16s %7s %7s %7s %7s %7s %7s %7s\n","","","","","KD/match","m1t/l","m2t/l","fnt/l","dpt/l","thr","hvy","adr"
  for(i=1;i<=NC;i++){ c=C[i]; if(sc[c]==0) continue
    printf "%-6s %5s %6s  %-16s %7.2f %5d/%-4d %5d/%-4d %5d/%-4d %5d/%-4d %7.1f %7.1f %7.1f\n", c, "", "", "", kd[c]/n[c], m1t[c], m1l[c], m2t[c], m2l[c], fnt[c], fnl[c], dps[c], dpl[c], thr[c]/sc[c], hvy[c]/sc[c], adr[c]/sc[c] }
  printf "\nข้ามไป: rng!=5.0 = %d | ไม่มี score = %d | ไม่มีบิต cfg = %d | นอกกรอบเวลารายจอ = %d\n", skipRng, skipNoScore, skipNoBits, skipWin
  PROCINFO["sorted_in"]="@ind_str_asc"
  for(s in seenScr) printf "  แถวที่ใช้ได้ %s = %d\n", s, seenScr[s]
}
