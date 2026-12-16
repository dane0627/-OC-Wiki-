(function retention8868(){
  "use strict";
  if (location.protocol!=="https:" || location.hostname!=="oc-wiki-a4c.pages.dev" || typeof home!=="function" || typeof portable87!=="undefined"&&portable87) return;
  const root=()=>document.getElementById("main");
  const E=(tag,txt,cls)=>{const e=document.createElement(tag);if(txt!==undefined)e.textContent=String(txt);if(cls)e.className=cls;return e};
  const B=(txt,fn,primary=false)=>{const b=E("button",txt,"btn"+(primary?" primary":""));b.type="button";b.onclick=fn;return b};
  const A=(txt,h)=>{const a=E("a",txt);a.href=h;return a};
  const tr=(ko,en,ja)=>{const l=document.documentElement.lang||"ko";return l.startsWith("ja")?ja:l.startsWith("ko")?ko:en};
  const uuid=x=>typeof x==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(x);
  const scoped=k=>"ocwiki-retention8868:"+String(typeof accountScope88==="undefined"?"guest":accountScope88||"guest")+":"+k;
  const read=(k,def)=>{try{const x=JSON.parse(localStorage.getItem(scoped(k))||"null");return x===null?def:x}catch{return def}};
  const write=(k,v)=>{try{localStorage.setItem(scoped(k),JSON.stringify(v));return true}catch{toast(tr("저장 공간이 부족합니다.","Storage is unavailable.","保存領域が不足しています。"));return false}};
  const follows=()=>{const x=read("follows",[]);return Array.isArray(x)?x.filter(v=>v&&uuid(v.id)).slice(0,30):[]};
  const recents=()=>{const x=read("recent",[]);return Array.isArray(x)?x.filter(v=>v&&typeof v.id==="string").slice(0,10):[]};
  const note=(p,txt)=>p.append(E("p",txt,"help"));
  const tools=p=>{const e=E("div",undefined,"tools");p.append(e);return e};
  const section=(p,title)=>{const e=E("section",undefined,"editpanel retention8868");e.style.marginTop="12px";e.append(E("h3",title));p.append(e);return e};
  const day=()=>new Intl.DateTimeFormat("sv-SE",{timeZone:"Asia/Seoul",year:"numeric",month:"2-digit",day:"2-digit"}).format(new Date());
  const questions=[
  ["캐릭터가 가장 잃기 두려워하는 것은?","What does your character fear losing most?","キャラクターが最も失うのを恐れるものは？"],
  ["아무도 모르는 사소한 습관은?","What small habit does nobody know about?","誰も知らない小さな癖は？"],
  ["처음 만난 사람에게 어떤 인상을 남기는가?","What first impression do they leave?","初対面でどんな印象を残す？"],
  ["과거의 자신에게 한마디 한다면?","What would they tell their younger self?","過去の自分に一言伝えるなら？"],
  ["가장 믿는 사람과 갈등한다면?","How would they handle conflict with their closest ally?","最も信頼する人と対立したら？"],
  ["평범한 휴일을 어떻게 보내는가?","How do they spend an ordinary day off?","普通の休日をどう過ごす？"],
  ["절대 포기하지 않을 신념은?","Which belief would they never abandon?","絶対に譲れない信念は？"],
  ["어떤 상황에서 거짓말을 하는가?","When would they lie?","どんな時に嘘をつく？"],
  ["가장 소중한 물건과 그 이유는?","What object matters most to them, and why?","最も大切な物とその理由は？"],
  ["자신의 약점을 어떻게 받아들이는가?","How do they handle their weaknesses?","自分の弱点をどう受け止める？"],
  ["한 가지 기억을 되돌릴 수 있다면?","Which memory would they revisit?","一つの記憶に戻れるなら？"],
  ["어떤 종류의 친절에 약한가?","What kind of kindness disarms them?","どんな優しさに弱い？"],
  ["자신만의 정의란 무엇인가?","What does justice mean to them?","自分にとって正義とは？"],
  ["계획에 없던 위기를 만나면?","How do they respond to an unexpected crisis?","予期せぬ危機にどう対処する？"],
  ["다른 캐릭터가 자신을 오해하는 부분은?","What do others misunderstand about them?","他人に誤解されている点は？"],
  ["세상에서 가장 편안하다고 느끼는 장소는?","Where do they feel most at home?","最も落ち着く場所は？"],
  ["어떤 말에 가장 쉽게 화를 내는가?","Which words anger them most easily?","どんな言葉に怒りやすい？"],
  ["10년 뒤 어떤 모습이 되고 싶은가?","Who do they want to become in ten years?","10年後どんな自分になりたい？"],
  ["친구에게 선물을 준다면 무엇을 고르는가?","What gift would they choose for a friend?","友人への贈り物に何を選ぶ？"],
  ["자신을 상징하는 색과 그 이유는?","What color represents them, and why?","自分を象徴する色とその理由は？"],
  ["혼자 있을 때와 함께 있을 때 어떻게 다른가?","How are they different alone and with others?","一人の時と誰かといる時の違いは？"],
  ["실패한 뒤 가장 먼저 하는 행동은?","What do they do first after failing?","失敗した後、最初にすることは？"],
  ["자신의 세계에서 당연하지만 낯선 문화는?","What custom is normal in their world but strange elsewhere?","世界では普通だが他所では奇妙な習慣は？"],
  ["가장 자신 있는 능력은 무엇인가?","What skill are they most confident in?","最も自信のある能力は？"],
  ["누구에게도 말하지 못한 꿈이 있는가?","What dream have they never told anyone?","誰にも話していない夢は？"],
  ["어떤 순간에 자신이 살아 있다고 느끼는가?","When do they feel most alive?","どんな時に生きていると実感する？"],
  ["반드시 지키고 싶은 약속은?","Which promise must they keep?","必ず守りたい約束は？"],
  ["가장 견디기 어려운 일상의 불편은?","What everyday annoyance is hardest for them to tolerate?","最も耐え難い日常の不便は？"],
  ["자신과 정반대인 인물에게 끌리는가?","Are they drawn to someone completely unlike them?","正反対の人物に惹かれる？"],
  ["그들이 사라진다면 세계는 어떻게 변하는가?","How would their world change if they disappeared?","彼らがいなくなったら世界はどう変わる？"],
  ["자신의 이야기를 한 문장으로 요약한다면?","How would they summarize their story in one sentence?","自分の物語を一文にまとめるなら？"]];
  const question=()=>{const n=Math.floor(Date.parse(day()+"T00:00:00Z")/86400000)%questions.length;return tr(...questions[n])};
  let pending=null;
  const oldEdit=edit;
  edit=function(d){
    let p=pending;pending=null;
    if(p && d?.id===p.id && route()[0]==="edit"){
      const saved=savedDraft();if(saved?.draft?.id===d.id)d=clone(saved.draft);
      let sections=Array.isArray(d.sections)?d.sections:(d.sections=[]);
      const sectionTitle=tr("오늘의 자캐 질문","Daily character questions","今日のキャラクター質問");
      let sec=sections.find(x=>x.title===sectionTitle);
      if(!sec){sec={title:sectionTitle,body:""};sections.push(sec)}
      sec.body=(sec.body?sec.body+"\n\n":"")+p.date+"\n"+p.q+"\n"+p.answer;
      let r=oldEdit.call(this,d);dirty=true;stashDraft();return r;
    }
    return oldEdit.apply(this,arguments)
  };
  function answer(){
    const chars=db.docs.filter(d=>d.type==="캐릭터"&&d.title);
    if(!chars.length){if(confirm(tr("먼저 캐릭터 문서를 만들까요?","Create a character document first?","先にキャラクター文書を作りますか？")))navigate("new/"+encodeURIComponent("캐릭터"));return}
    showModal("");let m=document.getElementById("modalbox");m.append(E("h2",tr("오늘의 자캐 질문","Daily character question","今日のキャラクター質問")),E("p",question()));
    let label=E("label",tr("추가할 캐릭터","Character","追加するキャラクター")),sel=E("select");for(const d of chars){let o=E("option",d.title);o.value=d.id;sel.append(o)}label.append(sel);m.append(label);
    let ta=E("textarea");ta.rows=5;ta.maxLength=3000;ta.placeholder=tr("답변을 작성하세요.","Write your answer.","回答を書いてください。");m.append(ta);
    let t=tools(m);t.append(B(tr("문서 편집에 추가","Add to document editor","文書編集に追加"),()=>{let d=get(sel.value),a=ta.value.trim();if(!d||!a){toast(tr("문서와 답변을 확인하세요.","Select a document and write an answer.","文書と回答を確認してください。"));return}let sd=savedDraft();if(sd?.draft&&sd.draft.id!==d.id){toast(tr("다른 문서의 저장된 초안을 먼저 마무리해 주세요.","Finish the other saved draft first.","別の保存済み下書きを先に完了してください。"));return}if(dirty){toast(tr("현재 편집을 먼저 저장하세요.","Save the current edit first.","現在の編集を先に保存してください。"));return}pending={id:d.id,date:day(),q:question(),answer:a};closeModal();navigate("edit/"+encodeURIComponent(d.id));},true),B(tr("닫기","Close","閉じる"),closeModal));
    note(m,tr("자동으로 공개되지 않으며 편집 화면에서 저장해야 반영됩니다.","Nothing is published automatically; save in the editor.","自動公開されません。編集画面で保存してください。"))
  }
  function recordDoc(d){if(!d||!get(d.id)||renderingRemote||route()[0]!=="doc")return;let arr=recents().filter(v=>v.id!==d.id);write("recent",[{id:d.id,at:Date.now()},...arr].slice(0,10))}
  const oldDoc=doc;doc=function(d){let r=oldDoc.apply(this,arguments);recordDoc(d);return r};
  let cache=new Map(),pendingFetch=new Map();
  async function statuses(ids,force=false){
    const key=[...new Set(ids)].sort().join(",");
    if(!key)return [];
    let c=cache.get(key);if(!force&&c&&Date.now()-c.at<300000)return c.rows;
    if(pendingFetch.has(key))return pendingFetch.get(key);
    const req=fetch(REGISTRY885+"/rest/v1/rpc/oc_follow_status8868",{method:"POST",headers:{apikey:REGISTRY_KEY885,"Content-Type":"application/json"},body:JSON.stringify({p_ids:key.split(",")}),credentials:"omit",cache:"no-store",referrerPolicy:"no-referrer",signal:AbortSignal.timeout(10000)}).then(async r=>{if(!r.ok)throw Error("status");return r.json()}).then(x=>{if(!x.ok||!Array.isArray(x.rows))throw Error("status");cache.set(key,{at:Date.now(),rows:x.rows});if(cache.size>20)cache.delete(cache.keys().next().value);return x.rows}).finally(()=>pendingFetch.delete(key));
    pendingFetch.set(key,req);return req
  }
  const publicURL=r=>r&&uuid(r.id)&&/^[A-Za-z0-9_-]{43}$/.test(r.key||"")?"https://oc-wiki-a4c.pages.dev/?shared=1#snapshot/s"+r.id+"."+r.key:null;
  async function toggleFollow(id,button){
    const a=follows();if(a.some(v=>v.id===id)){if(write("follows",a.filter(v=>v.id!==id)))paintFollowButtons();return}
    if(a.length>=30){toast(tr("구독은 최대 30개입니다.","Follow up to 30 wikis.","購読は最大30件です。"));return}
    button.disabled=true;const scope=scoped("follows");
    try{const rows=await statuses([id]);const r=rows.find(v=>v.id===id);if(scope!==scoped("follows"))return;if(!r||!publicURL(r)){toast(tr("현재 공개 목록에 없는 위키입니다.","This wiki is no longer publicly listed.","公開一覧にないウィキです。"));return}
      let current=follows();if(current.some(v=>v.id===id))return;if(current.length>=30)return;if(write("follows",[{id,seen:r.updated},...current])){paintFollowButtons();toast(tr("관심 위키 구독 완료","Wiki followed","ウィキを購読しました"))}
    }catch{toast(tr("구독 확인에 실패했습니다.","Could not verify the wiki.","購読の確認に失敗しました。"))}finally{button.disabled=false}
  }
  function paintFollowButtons(){for(const b of root()?.querySelectorAll("[data-follow8868]")||[]){let on=follows().some(x=>x.id===b.dataset.follow8868);b.textContent=on?tr("구독 중 · 해제","Following · Unfollow","購読中・解除"):tr("구독하기","Follow","購読する");b.setAttribute("aria-pressed",String(on))}}
  function mountFollowButtons(){
    if(route()[0]!=="community")return;
    for(const row of root()?.querySelectorAll(".unifiedRow8841,.catalogRow8840")||[]){
      if(row.querySelector("[data-follow8868]"))continue;
      const a=[...row.querySelectorAll("a[href]")].find(a=>{try{const u=new URL(a.href);return u.origin===location.origin&&/^#snapshot\/s[0-9a-f-]{36}\.[A-Za-z0-9_-]{43}(?:\/|$)/i.test(u.hash)}catch{return false}});
      if(!a)continue;const id=new URL(a.href).hash.slice(11,47);if(!uuid(id))continue;
      let b=B("",()=>toggleFollow(id,b));b.dataset.follow8868=id;(row.querySelector(".unifiedTools8841")||row).append(b)
    }
    paintFollowButtons()
  }
  // Only remember wikis confirmed in the public catalog. Never store link-only/private share keys.
  const publicRecents=()=>{const a=read("publicRecent",[]);return Array.isArray(a)?a.filter(uuid).slice(0,5):[]};
  if(window.ocRelease8846?.snapshot){
    const original=window.ocRelease8846.snapshot;
    window.ocRelease8846.snapshot=function(main,p,token,d){
      const result=original.apply(this,arguments);
      const match=/^s([0-9a-f-]{36})\.([A-Za-z0-9_-]{43})$/i.exec(token||"");
      if(!match||!uuid(match[1])||!main.querySelector(".dochead,h1")||main.querySelector("[data-comments8834][hidden]"))return result;
      const id=match[1],key=match[2],scope=scoped("publicRecent");
      statuses([id]).then(rows=>{
        if(scope!==scoped("publicRecent")||route()[0]!=="snapshot"||route()[1]!==token||!main.isConnected)return;
        const w=rows.find(r=>r.id===id&&r.key===key&&publicURL(r));if(!w)return;
        write("publicRecent",[id,...publicRecents().filter(x=>x!==id)].slice(0,5));
        if(!main.querySelector("[data-follow8868]")){
          const b=B("",()=>toggleFollow(id,b));b.dataset.follow8868=id;
          const bar=E("div",undefined,"tools");bar.append(b);(main.querySelector(".dochead")||main.querySelector("h1"))?.after(bar);paintFollowButtons();
        }
      }).catch(()=>{});
      return result;
    };
  }
  function recentPublicPanel(p){
    const ids=publicRecents();if(!ids.length)return;
    const c=section(p,tr("최근 열람한 공개 위키","Recently viewed public wikis","最近閲覧した公開Wiki"));
    const scope=scoped("publicRecent");let list=E("div");c.append(list);
    statuses(ids).then(rows=>{if(!c.isConnected||scope!==scoped("publicRecent"))return;const shown=ids.map(id=>rows.find(x=>x.id===id)).filter(x=>publicURL(x));if(!shown.length){c.remove();return}for(const x of shown){const line=E("div",undefined,"listrow");line.append(A(x.title,publicURL(x)));list.append(line)}}).catch(()=>{if(c.isConnected)c.remove()});
  }
  function followPanel(p){
    let panel=section(p,tr("관심 위키 · 새 소식","Following · Updates","購読ウィキ・新着情報")), list=E("div"), st=E("p","","help");panel.append(st,list);
    const bar=tools(panel);bar.append(B(tr("공개 위키 탐색","Explore public wikis","公開ウィキを探す"),()=>navigate("community")));
    const refresh=B(tr("새 소식 확인","Check updates","新着を確認"),()=>load(true));bar.append(refresh);
    const scope=scoped("follows");
    async function load(force=false){
      if(!panel.isConnected)return;let a=follows();list.replaceChildren();
      if(!a.length){st.textContent=tr("공개 위키 목록에서 구독하면 업데이트를 여기서 확인할 수 있어요.","Follow public wikis to see their updates here.","公開ウィキを購読すると、ここで新着を確認できます。");return}
      refresh.disabled=true;st.textContent=tr("공개 업데이트 확인 중…","Checking updates…","更新を確認中…");
      try{const rows=await statuses(a.map(v=>v.id),force);if(!panel.isConnected||scope!==scoped("follows"))return;list.replaceChildren();let count=0;
        for(const x of follows()){
          const r=rows.find(v=>v.id===x.id), url=publicURL(r), line=E("div",undefined,"listrow");list.append(line);
          if(!url){line.append(E("p",tr("공개 종료 또는 만료된 위키","Unavailable or expired wiki","公開終了または期限切れ")));}else{
            const changed=!!x.seen&&x.seen!==r.updated;if(changed)count++;
            let title=A(r.title||tr("제목 없음","Untitled","無題"),url);
            title.onclick=()=>write("follows",follows().map(v=>v.id===x.id?{...v,seen:r.updated}:v));
            line.append(title,E("p",(changed?tr("새 업데이트 · ","New update · ","新着・"):"")+tr("공개 문서 ","Public documents ","公開文書 ")+Number(r.count||0),"help"));
            if(changed)line.append(B(tr("읽음 처리","Mark as read","既読にする"),()=>{if(write("follows",follows().map(v=>v.id===x.id?{...v,seen:r.updated}:v)))load()}))
          }
          line.append(B(tr("구독 해제","Unfollow","購読解除"),()=>{if(write("follows",follows().filter(v=>v.id!==x.id)))load()}))
        }
        st.textContent=count?tr("업데이트된 위키 ","Updated wikis: ","更新されたウィキ ")+count:tr("새 업데이트 없음","No new updates","新しい更新はありません");
      }catch{if(panel.isConnected)st.textContent=tr("확인 실패. 다시 시도하세요.","Could not check. Try again.","確認できません。再試行してください。")}finally{refresh.disabled=false}
    }
    let obs;if("IntersectionObserver"in window){obs=new IntersectionObserver(es=>{if(es.some(e=>e.isIntersecting)){obs.disconnect();load()}},{rootMargin:"150px"});obs.observe(panel)}else load()
  }
  function mountHome(){
    const m=root();if(!m||route()[0]!=="home"||m.querySelector("#retention8868")||!m.querySelector(".hero"))return;
    const host=E("div");host.id="retention8868";host.className="retention8868";host.dataset.locale=document.documentElement.lang;m.querySelector(".hero").after(host);
    const recent=section(host,tr("최근 작업 이어하기","Continue creating","最近の作業を続ける"));
    const sorted=[...db.docs].filter(d=>d.title).sort((a,b)=>String(b.updated||"").localeCompare(String(a.updated||""))).slice(0,4);
    const sd=savedDraft();if(sd?.draft)note(recent,tr("저장된 미완성 초안: ","Saved draft: ","保存済み下書き: ")+(sd.draft.title||tr("제목 없음","Untitled","無題")));
    if(sd?.draft)recent.append(B(tr("초안 이어쓰기","Resume draft","下書きを続ける"),()=>{const b=document.getElementById("resumeDraft");if(b)b.click();else toast(tr("대문의 초안 버튼을 이용하세요.","Use the existing draft control.","既存の下書きボタンを使用してください。"))},true));
    if(!sorted.length)note(recent,tr("첫 캐릭터를 만들면 이곳에 최근 작업이 표시됩니다.","Create your first character to see recent work here.","最初のキャラクターを作るとここに表示されます。"));
    for(const d of sorted){let row=E("div",undefined,"listrow");row.append(A(d.title,"#doc/"+encodeURIComponent(d.id)),E("p",d.type+" · "+String(d.updated||"").slice(0,10),"help"),B(tr("편집","Edit","編集"),()=>navigate("edit/"+encodeURIComponent(d.id))));recent.append(row)}
    let viewed=recents().map(v=>get(v.id)).filter(Boolean).slice(0,4);if(viewed.length){recent.append(E("h4",tr("최근 열람한 내 문서","Recently viewed documents","最近閲覧した文書")));let r=tools(recent);for(const d of viewed)r.append(A(d.title,"#doc/"+encodeURIComponent(d.id)))}
    const q=section(host,tr("오늘의 자캐 질문","Daily character question","今日のキャラクター質問"));q.append(E("p",question()));tools(q).append(B(tr("캐릭터 문서에 답변하기","Answer in character document","キャラクター文書に回答"),answer,true));
    const stats=section(host,tr("나의 창작 기록","My creative progress","創作の記録"));const docs=db.docs, chars=docs.filter(d=>d.type==="캐릭터").length, rel=docs.reduce((n,d)=>n+(Array.isArray(d.relations)?d.relations.length:0),0);
    let grid=E("div");grid.style.cssText="display:grid;grid-template-columns:repeat(auto-fit,minmax(95px,1fr));gap:8px";
    for(const [k,n] of [[tr("전체 문서","Documents","文書"),docs.length],[tr("캐릭터","Characters","キャラクター"),chars],[tr("관계 설정","Relations","関係"),rel],[tr("이번 달 갱신","Updated this month","今月の更新"),docs.filter(d=>String(d.updated||"").slice(0,7)===day().slice(0,7)).length]]){let a=E("div",undefined,"notice");a.style.margin="0";a.append(E("strong",n),E("div",k,"help"));grid.append(a)}stats.append(grid);
    note(stats,tr("최근 6개월 동안 마지막으로 수정한 문서 수","Documents by last modification over six months","直近6か月の最終更新文書数"));
    const date=new Date(day()+"T00:00:00Z");let months=[];for(let i=5;i>=0;i--){let x=new Date(Date.UTC(date.getUTCFullYear(),date.getUTCMonth()-i,1)).toISOString().slice(0,7);months.push([x,docs.filter(d=>String(d.updated||"").slice(0,7)===x).length])}
    let max=Math.max(1,...months.map(v=>v[1]));for(const [month,n] of months){let row=E("div");row.style.cssText="display:grid;grid-template-columns:76px 1fr 26px;align-items:center;gap:8px;margin:5px 0";let track=E("div");track.style.cssText="background:var(--line,#ddd);height:10px;border-radius:5px;overflow:hidden";let fill=E("div");fill.style.cssText="height:100%;background:#418f85;width:"+(100*n/max)+"%";track.append(fill);row.append(E("small",month),track,E("small",n));stats.append(row)}
    followPanel(host);
    recentPublicPanel(host);
    const collab=section(host,tr("친구와 함께 창작","Create with friends","友達と共同創作"));note(collab,tr("공동 문서 작성과 참가자별 캐릭터·관계도 관리","Co-edit documents and manage group characters and relationships.","共同編集と参加者ごとのキャラクター・関係図管理"));tools(collab).append(B(tr("공동편집 작업공간","Shared workspace","共同編集"),()=>navigate("team8814"),true),B(tr("커뮤그룹","Community group","コミュグループ"),()=>navigate("groups")));
  }
  const oldHome=home;home=function(){let r=oldHome.apply(this,arguments);mountHome();return r};
  const oldLocal=localize8;localize8=function(){let r=oldLocal.apply(this,arguments);let panel=root()?.querySelector("#retention8868");if(panel&&panel.dataset.locale!==document.documentElement.lang){panel.remove();mountHome();let p=root()?.querySelector("#retention8868");if(p)p.dataset.locale=document.documentElement.lang}return r};
  let scheduled=false;function schedule(){if(scheduled)return;scheduled=true;requestAnimationFrame(()=>{scheduled=false;mountHome();mountFollowButtons()})}
  if(root())new MutationObserver(m=>{if(route()[0]==="community"&&m.some(x=>[...x.addedNodes].some(n=>n.nodeType===1&&(n.matches?.(".unifiedRow8841,.catalogRow8840")||n.querySelector?.(".unifiedRow8841,.catalogRow8840")))))schedule()}).observe(root(),{childList:true,subtree:true});
  window.addEventListener("hashchange",schedule);mountHome();mountFollowButtons();
})();
