#!/usr/bin/gawk -f
# เฟส 1: tally arm A (ปิดทั้ง 6) vs arm B (เปิดทั้ง 6) จากบิต cfg เท่านั้น
# usage: gawk -v ends="DARK_TOILET498765320=02:46:50;lion007991=02:51:43;KAT_498765320=03:40:11" -f p1.awk stats_*.txt
# ends = เวลา (01-01) ที่จอนั้นเริ่มเฟส 2 -> แถวหลังจากนั้นไม่ใช่เฟส 1
# วัน 12-31 ถือเป็นเฟส 1 ทั้งหมด (ยังไม่ deploy v1.49 ทุกแถวเป็น v1.48)
function pv(line, key,  v){ if(match(line, "(^| )" key " -?[0-9.]+")){ v=substr(line,RSTART,RLENGTH); gsub(/[^0-9.-]/,"",v); return v+0 } return "" }
function bitv(line, key,  v){ if(match(line, key "[01]")){ v=substr(line,RSTART,RLENGTH); return substr(v,length(v),1)+0 } return -1 }
function wlo(w,n,  z,p,den){ if(n==0) return 0; z=1.96; p=w/n; den=(1+z*z/n); return (p + z*z/(2*n) - z*sqrt((p*(1-p)+z*z/(4*n))/n))/den }
function whi(w,n,  z,p,den){ if(n==0) return 0; z=1.96; p=w/n; den=(1+z*z/n); return (p + z*z/(2*n) + z*sqrt((p*(1-p)+z*z/(4*n))/n))/den }
BEGIN{ if(ends!=""){ ns=split(ends,PARTS,";"); for(i=1;i<=ns;i++){ if(PARTS[i] ~ /=/){ eq=index(PARTS[i],"="); EN[substr(PARTS[i],1,eq-1)]=substr(PARTS[i],eq+1) } } } }
{ line=$0
  if(line !~ /MATCH/ || line !~ /v1\.48/) next
  scr=FILENAME; sub(/^.*stats_/,"",scr); sub(/\.txt$/,"",scr)
  if((scr in EN) && substr(line,1,5)=="01-01" && substr(line,7,8) >= EN[scr]) { afterP2++; next }
  gm=bitv(line,"gm"); pm=bitv(line,"pm"); sm=bitv(line,"sm"); mx=bitv(line,"mx"); p1=bitv(line,"p1"); dp=bitv(line,"dp")
  if(gm<0||mx<0||p1<0||dp<0) { noBits++; next }
  on=(gm==1)+(pm==1)+(sm==1)+(mx==1)+(p1==1)+(dp==1)
  if(on==6) arm="B"; else if(on==0) arm="A"; else { partial++; next }
  if(match(line,/rng[0-9.]+/)){ rng=substr(line,RSTART+3,RLENGTH-3)+0 } else { rng=0 }
  if(onlyrng!="" && rng != onlyrng+0) { otherRng++; next }
  rngArm[arm, (rng==5)?"rng5":"rngOld"]++
  if(!match(line,/score -?[0-9]+-[0-9]+/)) { noScore[arm]++; next }
  s=substr(line,RSTART+6,RLENGTH-6); split(s,a,"-")
  if(a[1]==""||a[2]=="") { noScore[arm]++; next }
  n[arm]++
  if(a[1]+0==a[2]+0) { res[arm,"D"]++; next }
  res[arm,(a[1]+0>a[2]+0)?"W":"L"]++; kd[arm]+=a[1]-a[2]
  if(match(line,/\| [0-9]+s/)){ dur[arm]+=substr(line,RSTART+2,RLENGTH-3)+0 }
  if(match(line,/T[0-9]+\/L[0-9]+\/P[0-9]+/)){ tp=substr(line,RSTART,RLENGTH); gsub("[^0-9/]","",tp); split(tp,tq,"/")
    T[arm]+=tq[1]; L[arm]+=tq[2]; P[arm]+=tq[3]; tn[arm]++ }
}
END{
  printf "%-4s %5s %6s  %-18s %7s %7s %7s %7s %7s\n","arm","n","win%","(W-L-D) CI95","KD/m","dur","T/match","land%","P/match"
  for(i=1;i<=2;i++){ ar=(i==1)?"A":"B"; N=n[ar]; if(N==0){ printf "%-4s  (ไม่มีแถว)\n", ar; continue }
    w=res[ar,"W"]; l=res[ar,"L"]; d=res[ar,"D"]; dec=w+l
    printf "%-4s %5d %5.1f%%  %2d-%2d-%2d [%4.1f-%4.1f] %7.2f %7.0f %8.1f %6.1f%% %7.1f\n", ar, N, (dec?100*w/dec:0), w, l, d, 100*wlo(w,dec), 100*whi(w,dec), kd[ar]/N, (N?dur[ar]/N:0), (tn[ar]?T[ar]/tn[ar]:0), (T[ar]?100*L[ar]/T[ar]:0), (tn[ar]?P[ar]/tn[ar]:0) }
  printf "\nแถวที่ตกรอบ: หลังเฟส 2 = %d | บิตไม่ครบ = %d | กึ่งเปิดกึ่งปิด = %d | rng อื่น = %d | ไม่มี score = %d/%d\n", afterP2, noBits, partial, otherRng, noScore["A"], noScore["B"]
  printf "แยกตามช่วง rng: A(rngเก่า %d, A(rng5 %d, B(rngเก่า %d, B(rng5 %d\n", rngArm["A","rngOld"], rngArm["A","rng5"], rngArm["B","rngOld"], rngArm["B","rng5"]
}
