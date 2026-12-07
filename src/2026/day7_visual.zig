//! Writes an HTML page that plots the day 7 locations and the rules linking them.
//! Usage: day7_visual [input.txt] [output.html]
const std = @import("std");
const day7 = @import("day7.zig");

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    const in_path = if (args.len > 1) args[1] else "src/2026/day7.txt";
    const out_path = if (args.len > 2) args[2] else "day7.html";

    day7.alloc = a;
    const input = try std.Io.Dir.cwd().readFileAlloc(io, in_path, a, .unlimited);
    const m = try day7.parse(input);

    // Locations found by following the rules one at a time (part 1) ...
    const direct = try a.alloc(?day7.Point, m.names.len);
    try day7.locateAll(m, direct);

    var out: std.Io.Writer.Allocating = .init(a);
    const w = &out.writer;
    try w.writeAll(head);

    // ... and those that only the whole system of rules pins down (part 2).
    try w.writeAll("const nodes=[");
    for (m.names, direct) |name, d| {
        const p, const kind: u8 = if (d) |p| .{ p, 0 } else if (day7.solveAll(m, name)) |p| .{ p, 1 } else |_| .{ .{ 0, 0 }, 2 };
        try w.print("{{n:\"{s}\",x:{d},y:{d},k:{d}}},", .{ name, p[0], p[1], kind });
    }
    try w.writeAll("];\nconst edges=[");
    for (m.rules) |r| switch (r.how) {
        .at => {},
        .offset => |o| try w.print("[{d},{d},0],", .{ o.from, r.target }),
        .between => |ab| try w.print("[{d},{d},1],[{d},{d},1],", .{ ab[0], r.target, r.target, ab[1] }),
    };
    try w.writeAll("];\nconst anchors=new Set([");
    for (m.rules) |r| if (r.how == .at) try w.print("{d},", .{r.target});
    try w.writeAll("]);\n");
    try w.writeAll(tail);

    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = out_path, .data = out.written() });
    std.debug.print("wrote {s}\n", .{out_path});
}

const head =
    \\<!doctype html>
    \\<html><head><meta charset="utf-8"><title>AoC 2026 day 7</title>
    \\<style>
    \\body{margin:0;font:13px system-ui,sans-serif;background:#0f1117;color:#ddd;overflow:hidden}
    \\#bar{position:fixed;top:0;left:0;right:0;padding:8px 12px;background:#181b24;display:flex;gap:16px;align-items:center;z-index:1}
    \\#bar input{background:#0f1117;color:#ddd;border:1px solid #444;padding:4px 6px}
    \\.dot{display:inline-block;width:10px;height:10px;border-radius:50%;margin-right:4px;vertical-align:-1px}
    \\svg{width:100vw;height:100vh;cursor:grab}
    \\#tip{position:fixed;pointer-events:none;background:#000c;padding:4px 8px;border-radius:4px;display:none}
    \\text{fill:#fff;font-weight:bold;paint-order:stroke;stroke:#000;stroke-width:3px}
    \\</style></head><body>
    \\<div id="bar"><b>Day 7</b>
    \\<span><span class="dot" style="background:#f5c542"></span>fixed (at)</span>
    \\<span><span class="dot" style="background:#4ea1ff"></span>resolved by following rules</span>
    \\<span><span class="dot" style="background:#c06cff"></span>needs the whole system</span>
    \\<label><input type="checkbox" id="showEdges" checked> rules</label>
    \\<input id="q" placeholder="find location…">
    \\<span id="info"></span></div>
    \\<svg id="svg"><g id="edges"></g><g id="pts"></g><g id="labels"></g></svg>
    \\<div id="tip"></div>
    \\<script>
    \\
;

const tail =
    \\const colors=["#4ea1ff","#c06cff"];
    \\const NS="http://www.w3.org/2000/svg",svg=document.getElementById("svg");
    \\const known=nodes.filter(n=>n.k<2);
    \\const xs=known.map(n=>n.x),ys=known.map(n=>n.y);
    \\let minX=Math.min(...xs),maxX=Math.max(...xs),minY=Math.min(...ys),maxY=Math.max(...ys);
    \\const pad=Math.max(maxX-minX,maxY-minY)*0.05+10;
    \\let vb={x:minX-pad,y:minY-pad,w:maxX-minX+2*pad,h:maxY-minY+2*pad};
    \\const r=Math.max(vb.w,vb.h)/400;
    \\function el(tag,attrs,parent){const e=document.createElementNS(NS,tag);for(const k in attrs)e.setAttribute(k,attrs[k]);parent.appendChild(e);return e}
    \\const eg=document.getElementById("edges"),pg=document.getElementById("pts"),lg=document.getElementById("labels");
    \\for(const [a,b,t] of edges){const p=nodes[a],q=nodes[b];if(p.k>1||q.k>1)continue;
    \\  el("line",{x1:p.x,y1:p.y,x2:q.x,y2:q.y,stroke:t?"#6a6f80":"#3f4a5e","stroke-width":1,"stroke-dasharray":t?"4 3":"","vector-effect":"non-scaling-stroke"},eg)}
    \\const dots=new Map();
    \\nodes.forEach((n,i)=>{if(n.k>1)return;
    \\  const special=n.n==="SHOVEL"||n.n==="X";
    \\  const c=el("circle",{cx:n.x,cy:n.y,r:special?r*2.5:r,fill:anchors.has(i)?"#f5c542":colors[n.k],stroke:special?"#fff":"none","stroke-width":r/2},pg);
    \\  c.addEventListener("mousemove",ev=>tip(ev,n,i));c.addEventListener("mouseleave",()=>tipEl.style.display="none");
    \\  dots.set(i,c);
    \\  if(special){const t=el("text",{x:n.x+r*3,y:n.y,"font-size":r*5},lg);t.textContent=n.n}});
    \\const unknown=nodes.length-known.length;
    \\document.getElementById("info").textContent=`${nodes.length} locations, ${edges.length} links`+(unknown?`, ${unknown} unresolved`:"");
    \\const tipEl=document.getElementById("tip");
    \\function tip(ev,n,i){tipEl.style.display="block";tipEl.style.left=ev.clientX+12+"px";tipEl.style.top=ev.clientY+12+"px";
    \\  tipEl.textContent=`${n.n}  (${n.x}, ${n.y})`+(anchors.has(i)?"  fixed":"")}
    \\function apply(){svg.setAttribute("viewBox",`${vb.x} ${vb.y} ${vb.w} ${vb.h}`)}
    \\apply();
    \\svg.addEventListener("wheel",ev=>{ev.preventDefault();const s=Math.exp(ev.deltaY*0.001),b=svg.getBoundingClientRect();
    \\  const k=Math.max(vb.w/b.width,vb.h/b.height),ox=vb.x+(vb.w-b.width*k)/2,oy=vb.y+(vb.h-b.height*k)/2;
    \\  const mx=ox+(ev.clientX-b.left)*k,my=oy+(ev.clientY-b.top)*k;
    \\  vb={x:mx-(mx-vb.x)*s,y:my-(my-vb.y)*s,w:vb.w*s,h:vb.h*s};apply()},{passive:false});
    \\let drag=null;
    \\svg.addEventListener("mousedown",ev=>{drag={x:ev.clientX,y:ev.clientY};svg.style.cursor="grabbing"});
    \\addEventListener("mouseup",()=>{drag=null;svg.style.cursor="grab"});
    \\addEventListener("mousemove",ev=>{if(!drag)return;const b=svg.getBoundingClientRect(),k=Math.max(vb.w/b.width,vb.h/b.height);
    \\  vb.x-=(ev.clientX-drag.x)*k;vb.y-=(ev.clientY-drag.y)*k;drag={x:ev.clientX,y:ev.clientY};apply()});
    \\document.getElementById("showEdges").onchange=e=>eg.style.display=e.target.checked?"":"none";
    \\let hit=null;
    \\document.getElementById("q").oninput=e=>{const q=e.target.value.trim().toUpperCase();
    \\  if(hit){hit.setAttribute("r",hit.dataset.r);hit.setAttribute("stroke","none")}hit=null;
    \\  const i=nodes.findIndex(n=>n.n===q&&n.k<2);if(i<0)return;hit=dots.get(i);
    \\  hit.dataset.r=hit.getAttribute("r");hit.setAttribute("r",r*4);hit.setAttribute("stroke","#f55");pg.appendChild(hit)};
    \\</script></body></html>
    \\
;
