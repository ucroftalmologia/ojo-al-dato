# Arma index.html del sitio a partir de la versión base del app y la capa de acceso.
import re,sys
base=open(sys.argv[1],encoding='utf-8').read()
capa=open('herramientas/capa.html',encoding='utf-8').read()
def rep(s,a,b):
    assert s.count(a)==1,(a[:70],s.count(a));return s.replace(a,b)
logo=re.search(r'<svg class="logo".*?</svg>',base,re.S).group(0).replace(' class="logo"','')
capa=capa.replace('__LOGO__',logo)
s=base
s=re.sub(r'<meta name="claude:search"[^>]*>','<meta name="description" content="Agenda de clases, rol de guardias y herramientas de los residentes de Oftalmología.">\n<meta name="robots" content="noindex">\n<meta property="og:title" content="Ojo al dato - Residentes Oftalmología">\n<meta property="og:description" content="Agenda de clases, rol de guardias y herramientas de los residentes de Oftalmología.">\n<meta property="og:type" content="website">\n<meta property="og:image" content="https://ucroftalmologia.github.io/ojo-al-dato/vista.png">\n<meta name="twitter:card" content="summary_large_image">\n<link rel="icon" type="image/svg+xml" href="icono.svg">\n<link rel="apple-touch-icon" href="icono.png">\n<meta name="theme-color" content="#f5f5f7">',s,count=1)
s=rep(s,'  <div class="ejemplo" id="ejemplo" data-vista="pago">','  <p class="sesion" id="sesion" hidden><b id="sesNombre"></b><span id="sesRol"></span><button type="button" class="enlace" id="sesClave">Cambiar contraseña</button><button type="button" class="enlace" id="sesSalir">Salir</button><span id="sesDicho" role="status"></span></p>\n  <div class="ejemplo" id="ejemplo" data-vista="pago">')
# la jefatura ahora se define por rol en Accesos
s=rep(s,'<label class="campo"><span>Jefe y cojefe de residentes, uno por línea</span>','<label class="campo" hidden><span>Jefe y cojefe de residentes, uno por línea</span>')
s=rep(s,'<summary>Listas: residentes, retinólogos, jefatura, cumpleaños y Drive</summary>','<summary>Listas: residentes, retinólogos, cumpleaños, Zoom y Drive</summary>')
i=s.index('<details class="hoja plegable"');j=s.index('</details>',i)+len('</details>')
acc='''
  <details class="hoja plegable" id="accesos" style="margin-top:12px"><summary>Accesos: quién puede entrar</summary>
    <div class="listas">
      <label class="campo"><span>Una persona por línea: correo, nombre, rol</span><textarea id="accTxt" style="min-height:220px" spellcheck="false" autocapitalize="off"></textarea><p style="margin:2px 0 0;font-size:13px;color:var(--tenue)">El rol puede ser residente, jefe o admin; si no lo escribe, queda como residente. Jefe sirve para jefe y cojefe: pueden marcar si una clase se dio y cambiar las listas. Admin además decide quién entra. Quien se borre de aquí deja de tener acceso.</p></label>
      <div class="acciones"><button class="btn" id="accGuardar" type="button">Guardar accesos</button><span class="dicho" id="accDicho" role="status"></span></div>
    </div>
  </details>'''
s=s[:j]+acc+s[j:]
s=rep(s,"function esJefe(){return R.est==='ok'&&!R.ro;}","function esJefe(){return R.est==='ok'&&!R.ro&&!!window.OJO&&(OJO.rol==='jefe'||OJO.rol==='admin');}")
s=rep(s,'por:yo,nota:nota','por:(window.OJO&&(OJO.nombre||OJO.correo))||yo,nota:nota')
# recordatorios dentro del app, sin correo
s=rep(s,"A.panel={tipo:'correo',ev:b2};pintarPanel();$('agPanel').scrollIntoView({block:'nearest'});$('agDicho').textContent='Clase marcada como dada.';","A.panel=null;pintarPanel();$('agDicho').textContent='Clase marcada como dada. A quien la dio le aparece el aviso de subirla al Drive.';if(window.OJO&&OJO.avisos)OJO.avisos();")
s=rep(s,'<label class="campo"><span>Correo de quien da la clase</span>','<label class="campo" hidden><span>Correo de quien da la clase</span>')
s=rep(s,'</header>','</header>\n<div class="avisos" id="avisos" hidden aria-live="polite"></div>')
k=s.rindex('<script>')
s=s[:k]+capa+s[k:]
open('index.html','w',encoding='utf-8').write(s)
print(len(s))
