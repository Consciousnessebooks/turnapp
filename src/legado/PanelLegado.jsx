import { useState, useCallback } from "react";
import { AlertTriangle, Bell, CheckCircle, Home, LogOut, Settings, Shield, Star, TrendingUp, UserPlus, Users } from "lucide-react";
// Admin del prototipo, todavía sin extraer (Fase 1b-3c, docs/DECISIONES.md N-15). El panel del
// profesional ya vive en src/features/profesional; la sesión y el login, en src/app y src/features.

// ─── COMPONENTS ───
function Toast({ msg, type }) {
  if (!msg) return null;
  const bg = type==="success"?"#059669":type==="error"?"#dc2626":"#0891b2";
  return <div role="status" aria-live="polite" style={{ position:"fixed",bottom:20,right:20,background:bg,color:"#fff",padding:"12px 20px",borderRadius:12,zIndex:9999,fontSize:13,fontWeight:600,boxShadow:"0 8px 24px rgba(0,0,0,.2)",maxWidth:340,animation:"slideUp .3s ease" }}>{msg}</div>;
}

function Badge({ color, children }) {
  return <span style={{ display:"inline-block",padding:"2px 8px",borderRadius:6,fontSize:11,fontWeight:700,background:`${color}18`,color,border:`1px solid ${color}30` }}>{children}</span>;
}

// ═══════════════════════════════════════════════
// MAIN APP
// ═══════════════════════════════════════════════
export default function PanelLegado({ onSalir }) {
  const [toast, setToast] = useState(null);
  const notify = useCallback((msg, type="success") => { setToast({msg,type}); setTimeout(()=>setToast(null),3000); }, []);

  const CSS = `* { box-sizing:border-box; margin:0; padding:0; }
  body { font-family:'DM Sans Variable',system-ui,sans-serif; }
  @keyframes fadeUp { from{opacity:0;transform:translateY(12px)} to{opacity:1;transform:translateY(0)} }
  @keyframes slideUp { from{opacity:0;transform:translateY(12px)} to{opacity:1;transform:translateY(0)} }
  button:active { transform:scale(.98); }
  input:focus,select:focus { outline:none; border-color:#0891b2!important; box-shadow:0 0 0 3px rgba(8,145,178,.1); }
  ::-webkit-scrollbar{width:5px} ::-webkit-scrollbar-thumb{background:#cbd5e1;border-radius:3px}`;

  return (
    <div style={{ fontFamily:"'DM Sans Variable',system-ui,sans-serif",background:"#0a0f1e",minHeight:"100vh",color:"#f1f5f9" }}>
      <style>{CSS}</style>
      <Admin onLogout={onSalir} notify={notify} />
      <Toast msg={toast?.msg} type={toast?.type} />
    </div>
  );
}

// ═══════════════════════════════════════════════
// SUPER ADMIN
// ═══════════════════════════════════════════════
function Admin({ onLogout, notify }) {
  const [tab, setTab] = useState("dashboard");
  const [profs] = useState([
    { id:1,name:"Dra. Ana García",spec:"Psicología",patients:23,plan:"Profesional",status:"activo",since:"Ene 2025",code:"TURNAPP-GARCIA" },
    { id:2,name:"Dr. Luis Martínez",spec:"Psicología",patients:8,plan:"Starter",status:"activo",since:"Feb 2025",code:"TURNAPP-MARTINEZ" },
    { id:3,name:"Lic. Paula Rodríguez",spec:"Psiquiatría",patients:45,plan:"Consultorio",status:"activo",since:"Dic 2024",code:"TURNAPP-RODRIGUEZ" },
    { id:4,name:"Dr. Marcos Pérez",spec:"Psicología",patients:3,plan:"Starter",status:"pendiente",since:"Mar 2025",code:null },
  ]);
  const totalPat = profs.reduce((s,p)=>s+p.patients,0);

  return (
    <div style={{ minHeight:"100vh",background:"#0d0820",color:"#f1f5f9" }}>
      <div style={{ display:"flex",justifyContent:"space-between",alignItems:"center",padding:"12px 20px",background:"#150b2e",borderBottom:"1px solid #2d1b69" }}>
        <div style={{ display:"flex",alignItems:"center",gap:8 }}>
          <Shield size={20} color="#a78bfa"/>
          <span style={{ fontWeight:800,fontSize:15 }}>TURNAPP</span>
          <span style={{ fontSize:11,padding:"2px 8px",borderRadius:6,background:"rgba(139,92,246,.15)",color:"#a78bfa",fontWeight:700 }}>Super Admin</span>
        </div>
        <button onClick={onLogout} style={{ display:"flex",alignItems:"center",gap:4,padding:"6px 12px",background:"transparent",border:"1px solid #4c1d95",color:"#a78bfa",borderRadius:8,cursor:"pointer",fontSize:12,fontWeight:600,fontFamily:"inherit" }}><LogOut size={14}/> Salir</button>
      </div>

      <div style={{ display:"flex",borderBottom:"1px solid #2d1b69",background:"#150b2e" }}>
        {[{k:"dashboard",l:"Dashboard",I:Home},{k:"profs",l:"Profesionales",I:Users},{k:"platform",l:"Plataforma",I:Settings}].map(t=>(
          <button key={t.k} onClick={()=>setTab(t.k)} style={{ flex:1,padding:"12px",border:"none",background:"transparent",borderBottom:tab===t.k?"2px solid #8b5cf6":"2px solid transparent",color:tab===t.k?"#a78bfa":"#4c1d95",cursor:"pointer",fontSize:12,fontWeight:700,fontFamily:"inherit",display:"flex",alignItems:"center",justifyContent:"center",gap:6 }}>
            <t.I size={16}/>{t.l}
          </button>
        ))}
      </div>

      <div style={{ maxWidth:860,margin:"0 auto",padding:"20px 16px" }}>
        {tab==="dashboard" && (
          <div style={{ animation:"fadeUp .3s ease" }}>
            <h2 style={{ fontSize:20,fontWeight:800,marginBottom:16 }}>Resumen</h2>
            <div style={{ display:"flex",gap:10,flexWrap:"wrap",marginBottom:20 }}>
              {[
                { label:"Profesionales",val:profs.length,Icon:Users,color:"#a78bfa" },
                { label:"Pacientes",val:totalPat,Icon:Users,color:"#06b6d4" },
                { label:"Costo infra",val:"$0",Icon:TrendingUp,color:"#10b981" },
              ].map(s=>(
                <div key={s.label} style={{ flex:"1 1 140px",background:"rgba(255,255,255,.04)",border:"1px solid rgba(255,255,255,.08)",borderRadius:14,padding:"16px 18px" }}>
                  <s.Icon size={20} color={s.color} style={{ marginBottom:8 }}/>
                  <div style={{ fontSize:22,fontWeight:800,color:s.color }}>{s.val}</div>
                  <div style={{ fontSize:12,color:"#64748b" }}>{s.label}</div>
                </div>
              ))}
            </div>
            <div style={{ background:"rgba(139,92,246,.08)",border:"1px solid rgba(139,92,246,.2)",borderRadius:14,padding:"16px 20px" }}>
              <div style={{ fontWeight:700,color:"#a78bfa",marginBottom:6,display:"flex",alignItems:"center",gap:6 }}><Shield size={16}/> Modelo A — Control Total</div>
              <div style={{ fontSize:13,color:"#94a3b8",lineHeight:1.7 }}>
                Martín crea manualmente todas las cuentas. No existe auto-registro. Jerarquía: Super Admin → Profesional → Paciente.
              </div>
            </div>
          </div>
        )}

        {tab==="profs" && (
          <div style={{ animation:"fadeUp .3s ease" }}>
            <div style={{ display:"flex",justifyContent:"space-between",alignItems:"center",marginBottom:16 }}>
              <h2 style={{ fontSize:20,fontWeight:800 }}>Profesionales</h2>
              <button onClick={()=>notify("Cuenta creada (demo)")} style={{ display:"flex",alignItems:"center",gap:6,padding:"9px 16px",background:"linear-gradient(135deg,#8b5cf6,#7c3aed)",color:"#fff",border:"none",borderRadius:10,fontWeight:700,cursor:"pointer",fontSize:13,fontFamily:"inherit" }}><UserPlus size={16}/> Crear cuenta</button>
            </div>
            {profs.map(p => (
              <div key={p.id} style={{ background:"rgba(255,255,255,.04)",border:"1px solid rgba(255,255,255,.07)",borderRadius:12,padding:"14px 18px",marginBottom:8,display:"flex",justifyContent:"space-between",alignItems:"center",flexWrap:"wrap",gap:10 }}>
                <div>
                  <div style={{ display:"flex",gap:6,alignItems:"center",marginBottom:4 }}>
                    <span style={{ fontWeight:700 }}>{p.name}</span>
                    <Badge color={p.plan==="Consultorio"?"#a78bfa":p.plan==="Profesional"?"#06b6d4":"#64748b"}>{p.plan}</Badge>
                    <Badge color={p.status==="activo"?"#10b981":"#f59e0b"}>{p.status}</Badge>
                  </div>
                  <div style={{ fontSize:12,color:"#64748b" }}>{p.spec} · {p.patients} pac. · desde {p.since}</div>
                  {p.code && <div style={{ fontSize:11,color:"#a78bfa",marginTop:3 }}>Código referido: {p.code}</div>}
                </div>
                <div style={{ display:"flex",gap:6 }}>
                  <button onClick={()=>notify(`Panel de ${p.name} (demo)`)} style={{ padding:"6px 12px",background:"rgba(139,92,246,.1)",color:"#a78bfa",border:"1px solid rgba(139,92,246,.25)",borderRadius:8,fontWeight:600,cursor:"pointer",fontSize:12,fontFamily:"inherit" }}>Ver panel</button>
                  <button onClick={()=>notify("Plan actualizado (demo)")} style={{ padding:"6px 12px",background:"rgba(255,255,255,.05)",color:"#94a3b8",border:"1px solid #334155",borderRadius:8,fontWeight:600,cursor:"pointer",fontSize:12,fontFamily:"inherit" }}>Editar</button>
                </div>
              </div>
            ))}
          </div>
        )}

        {tab==="platform" && (
          <div style={{ animation:"fadeUp .3s ease" }}>
            <h2 style={{ fontSize:20,fontWeight:800,marginBottom:16 }}>Plataforma</h2>
            {[
              { label:"Supabase",desc:"Base de datos · RLS activado",status:"Conectado",Icon:CheckCircle,color:"#10b981" },
              { label:"Vercel",desc:"Hosting PWA · Auto-deploy",status:"Activo",Icon:CheckCircle,color:"#10b981" },
              { label:"Web Push",desc:"Notificaciones nativas · $0",status:"Configurado",Icon:Bell,color:"#10b981" },
              { label:"MercadoPago",desc:"Cobro de suscripciones",status:"Pendiente",Icon:AlertTriangle,color:"#f59e0b" },
              { label:"Códigos referido",desc:"Descuentos por invitación",status:"Activo",Icon:Star,color:"#10b981" },
            ].map(s=>(
              <div key={s.label} style={{ background:"rgba(255,255,255,.04)",border:"1px solid rgba(255,255,255,.08)",borderRadius:12,padding:"14px 18px",marginBottom:8,display:"flex",justifyContent:"space-between",alignItems:"center" }}>
                <div style={{ display:"flex",alignItems:"center",gap:12 }}>
                  <s.Icon size={18} color={s.color}/>
                  <div><div style={{ fontWeight:700,marginBottom:2 }}>{s.label}</div><div style={{ fontSize:12,color:"#64748b" }}>{s.desc}</div></div>
                </div>
                <span style={{ fontSize:12,fontWeight:700,color:s.color }}>{s.status}</span>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
