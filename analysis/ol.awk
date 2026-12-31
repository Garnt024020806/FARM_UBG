#!/usr/bin/gawk -f
# เปรียบเทียบตัวเลขระหว่างแถว "ชนะ" vs "แพ้/เสมอ" (จาก scoreline) ในสภาพ rng5.0
# ใช้กับ 3 จอเท่านั้น: gawk -f ol.awk stats_A.txt stats_B.txt stats_C.txt
function pv(line, key,  v){ if(match(line, "(^| )" key " [0-9.]+")){ v=substr(line,RSTART,RLENGTH); gsub(/[^0-9.]/,"",v); return v+0 } return "" }
function pairv(line, key, which,  t){ if(match(line, "(^| )" key " [0-9]+/[0-9]+")){ t=substr(line,RSTART,RLENGTH)
    sub(/^[^ ]* /,"",t); sub(/^[^ ]* /,"",t); split(t,q,"/"); return (which==1? q[1]+0 : q[2]+0) } return "" }
{ line=$0
  if(line !~ /MATCH/ || line !~ /v1\.48/) next
  if(match(line,/rng[0-9.]+/)){ rng=substr(line,RSTART+3,RLENGTH-3)+0 } else { rng=0 }
  if(rng!=5) next
  if(!match(line,/score -?[0-9]+-[0-9]+/)) next
  s=substr(line,RSTART+6,RLENGTH-6); split(s,a,"-")
  if(a[1]==""||a[2]=="") next
  g = (a[1]+0 > a[2]+0) ? "W" : (a[1]+0==a[2]+0 ? "D" : "L")
  n[g]++
  if(match(line,/\| [0-9]+s/)) dur[g]+=substr(line,RSTART+2,RLENGTH-3)+0
  if(match(line,/T[0-9]+\/L[0-9]+\/P[0-9]+/)){ tp=substr(line,RSTART,RLENGTH); gsub("[^0-9/]","",tp); split(tp,tq,"/")
    T[g]+=tq[1]; L[g]+=tq[2]; P[g]+=tq[3]; tn[g]++ }
  v=pairv(line,"m1",1);  if(v!="")m1t[g]+=v
  v=pairv(line,"m1",2); if(v!="")m1l[g]+=v
  v=pairv(line,"m2",1); if(v!="")m2t[g]+=v
  v=pairv(line,"m2",2); if(v!="")m2l[g]+=v
  v=pairv(line,"fn",1); if(v!="")fnt[g]+=v
  v=pairv(line,"fn",2); if(v!="")fnl[g]+=v
  v=pairv(line,"pd",1);  if(v!="")pdo[g]+=v
  v=pairv(line,"pd",2);  if(v!="")pdz[g]+=v
  for(k in EXTRA){ v=pv(line,k); if(v!="") X[k,g]+=v }
  kc++
}
BEGIN{ split("tradeP thr hvy fire cut stunP pdm mh fop",E," "); for(i in E) EXTRA[E[i]]=1 }
END{
  printf "%-3s %4s %7s %8s %8s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s\n","grp","n","dur","T/m","land%","P/m","m1rate","m2rate","fnrate","tradeP","thr","hvy","fire","cut","stunP","pdm"
  NC=split("W L D",G," ")
  for(i=1;i<=NC;i++){ c=G[i]; if(n[c]==0) continue
    printf "%-3s %4d %7.0f %8.1f %6.1f%% %7.1f %6.1f%% %6.1f%% %6.1f%% %7.1f %7.1f %7.1f %7.1f %7.1f %7.1f %7.1f\n", c, n[c], dur[c]/n[c], \
      (tn[c]?T[c]/tn[c]:0), (T[c]?100*L[c]/T[c]:0), (tn[c]?P[c]/tn[c]:0), \
      (m1t[c]?100*m1l[c]/m1t[c]:0), (m2t[c]?100*m2l[c]/m2t[c]:0), (fnt[c]?100*fnl[c]/fnt[c]:0), \
      X["tradeP",c]/n[c], X["thr",c]/n[c], X["hvy",c]/n[c], X["fire",c]/n[c], X["cut",c]/n[c], X["stunP",c]/n[c], X["pdm",c]/n[c] }
  printf "\nชนะ %d แพ้ %d เสมอ %d (rng5, v1.48, 3 จอ)\n", n["W"], n["L"], n["D"]
}
