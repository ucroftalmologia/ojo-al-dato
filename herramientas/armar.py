# Arma index.html del sitio a partir de la versión base del app y la capa de acceso.
import re,sys
base=open(sys.argv[1],encoding='utf-8').read()
capa=open('herramientas/detalles.html',encoding='utf-8').read()+open('herramientas/capa.html',encoding='utf-8').read()
def rep(s,a,b):
    assert s.count(a)==1,(a[:70],s.count(a));return s.replace(a,b)
logo=re.search(r'<svg class="logo".*?</svg>',base,re.S).group(0).replace(' class="logo"','')
capa=capa.replace('__LOGO__',logo)
s=base
s=re.sub(r'<meta name="claude:search"[^>]*>','<meta name="description" content="Agenda de clases, rol de guardias y herramientas de los residentes de Oftalmología.">\n<meta name="robots" content="noindex">\n<meta property="og:title" content="Ojo al dato - Residentes Oftalmología">\n<meta property="og:description" content="Agenda de clases, rol de guardias y herramientas de los residentes de Oftalmología.">\n<meta property="og:type" content="website">\n<meta property="og:image" content="https://ucroftalmologia.github.io/ojo-al-dato/vista.png">\n<meta name="twitter:card" content="summary_large_image">\n<link rel="icon" type="image/svg+xml" href="icono.svg">\n<link rel="apple-touch-icon" href="icono.png">\n<meta name="theme-color" content="#f5f5f7">',s,count=1)
s=rep(s,'<!--SESION-->','<div class="sesion" id="sesion" hidden><button type="button" class="bola" id="cuentaBtn" aria-expanded="false" aria-controls="cuentaPanel" aria-label="Mi cuenta"></button>\n    <div class="desple" id="cuentaPanel" hidden><p><b id="sesNombre"></b><span id="sesRol"></span></p><button type="button" class="enlace" id="sesFoto" disabled>Mi foto</button><button type="button" class="enlace" id="sesClave">Cambiar contraseña</button><button type="button" class="enlace" id="sesSalir">Salir</button></div></div>')
# la jefatura ahora se define por rol en Accesos
s=rep(s,'<label class="campo"><span>Jefe y cojefe de residentes, uno por línea</span>','<label class="campo" hidden><span>Jefe y cojefe de residentes, uno por línea</span>')
s=rep(s,'<summary>Listas: residentes, retinólogos, jefatura, cumpleaños y Drive</summary>','<summary>Listas: residentes, médicos, cumpleaños, Zoom y Drive</summary>')
i=s.index('<details class="hoja plegable"');j=s.index('</details>',i)+len('</details>')
acc='''
  <details class="hoja plegable" id="accesos" style="margin-top:12px"><summary>Accesos: quién puede entrar</summary>
    <div class="listas">
      <label class="campo"><span>Una persona por línea: correo, nombre, rol</span><textarea id="accTxt" style="min-height:220px" spellcheck="false" autocapitalize="off"></textarea><p style="margin:2px 0 0;font-size:13px;color:var(--tenue)">El rol puede ser residente, asistente, jefe o admin; si no lo escribe, queda como residente. Asistente ve las guardias (sin poder cambiarlas), adónde referir, la guía de medicamentos y los congresos y charlas. Jefe sirve para jefe y cojefe: pueden marcar si una clase se dio y cambiar las listas. Admin además decide quién entra. Quien se borre de aquí deja de tener acceso.</p><p class="cuida" id="accDesde" hidden style="margin-top:8px"></p></label>
      <div class="acciones"><button class="btn" id="accGuardar" type="button">Guardar accesos</button><button class="btn sec" id="accVolver" type="button" hidden>Dejar la lista como estaba</button><span class="dicho" id="accDicho" role="status"></span></div>
    </div>
  </details>'''
s=s[:j]+acc+s[j:]
s=rep(s,"function esJefe(){return R.est==='ok'&&!R.ro;}","function esJefe(){return R.est==='ok'&&!R.ro&&!!window.OJO&&(OJO.rol==='jefe'||OJO.rol==='admin');}")
s=rep(s,'por:yo,nota:nota','por:(window.OJO&&(OJO.nombre||OJO.correo))||yo,nota:nota')
# recordatorios dentro del app, sin correo
s=rep(s,"A.panel={tipo:'correo',ev:b2};pintarPanel();$('agPanel').scrollIntoView({block:'nearest'});$('agDicho').textContent='Clase marcada como dada.';","A.panel=null;pintarPanel();$('agDicho').textContent='Clase marcada como dada. A quien la dio le aparece el aviso de subirla al Drive.';if(window.OJO&&OJO.avisos)OJO.avisos();")
s=rep(s,'<label class="campo"><span>Correo de quien da la clase</span>','<label class="campo" hidden><span>Correo de quien da la clase</span>')
s=rep(s,'</header>','</header>\n<p class="sesdicho" id="sesDicho" role="status"></p>\n<div class="avisos" id="avisosCg" hidden aria-live="polite"></div>\n<div class="avisos" id="avisos" hidden aria-live="polite"></div>')
# cargar el mes: solo jefatura y administración
s=rep(s,'  <div class="hoja" id="cajaCambios" style="margin-top:12px"><div class="mesnav" style="border-bottom:0"><h3 style="text-align:left;font-size:18px">Cambios de guardia registrados</h3>','''  <details class="hoja plegable" id="cargarMes" style="margin-top:12px"><summary>Cargar el mes</summary>
    <div class="listas">
      <p style="margin:0 0 12px;color:var(--tenue);font-size:15px">Suba tal como lo mandan el PDF de disponibilidad de Retina, el de disponibilidad médica o el rol general de Cirugía del Hospital México, o pegue el rol copiado de Excel, Word o WhatsApp. Antes de guardar verá cómo quedó.</p>
      <div class="acciones" style="margin:0 0 16px"><button class="btn sec" type="button" id="cmPdfBtn">Subir el PDF</button><input type="file" id="cmPdf" accept="application/pdf,.pdf" hidden></div>
      <div class="dos"><label class="campo"><span>Mes</span><select id="cmMes"></select></label><label class="campo"><span>Rol de</span><select id="cmHosp"><option value="HM">Hospital México</option><option value="HSRA">San Rafael de Alajuela</option><option value="HSJD">San Juan de Dios</option><option value="RET">Retina</option><option value="MED">Dispo. médica H. México</option><option value="MAL">Dispo. médica Alajuela</option></select></label></div>
      <label class="campo"><span>Rol copiado</span><textarea id="cmTxt" spellcheck="false" placeholder="1 Nombre Apellido&#10;2 Nombre Apellido&#10;3 Nombre Apellido"></textarea></label>
      <p style="margin:6px 0 0;font-size:14px;color:var(--tenue)">Sirve una lista por día, un calendario, o cada persona con sus días (Pablo: 4, 8, 12). Si la tabla trae una columna por hospital, incluya los encabezados y se cargan todos juntos.</p>
      <div class="acciones"><button class="btn" type="button" id="cmRevisar">Revisar</button><span class="dicho" id="cmDicho" role="status"></span></div>
      <div id="cmVista"></div>
    </div>
  </details>
'''+'  <div class="hoja" id="cajaCambios" style="margin-top:12px"><div class="mesnav" style="border-bottom:0"><h3 style="text-align:left;font-size:18px">Cambios de guardia registrados</h3>')
# registrar un cambio de guardia: cualquiera de la lista
s=rep(s,'<div class="cambios" id="cambios"></div>','''<div id="cgCaja"><button class="btn" type="button" id="cgAbrir">Registrar un cambio</button>
    <div id="cgForm" hidden>
      <label class="campo"><span>Quién cede la guardia</span><select id="cgDe"></select></label>
      <label class="campo"><span>Cuál guardia</span><select id="cgCual"></select></label>
      <label class="campo"><span>Quién la cubre</span><select id="cgA"></select></label>
      <label class="campo"><span>A cambio de</span><select id="cgOtra"></select></label>
      <label class="campo"><span>Nota (opcional)</span><input id="cgNota" type="text" maxlength="200"></label>
      <p id="cgRes" aria-live="polite"></p>
      <div class="acciones" style="margin:0"><button class="btn" type="button" id="cgOk">Guardar el cambio</button><button class="btn sec" type="button" id="cgCancelar">Cancelar</button></div>
    </div>
    <p class="dicho" id="cgDicho" role="status" style="margin:8px 0 0"></p></div><div class="cambios" id="cambios"></div>''')
capa+=open('herramientas/cargar.html',encoding='utf-8').read()
# guía (emergencias, medicamentos y congresos): las secciones van con las demás y su código después de la capa de acceso
ab,abjs=open('herramientas/guia.html',encoding='utf-8').read().split('<!--CORTE-->')
s=rep(s,'<!--ANTIB-->\n',ab)
capa+=abjs
# fotos y avatares
capa+=open('herramientas/caras.html',encoding='utf-8').read().replace('<!--CORTE-->','')
# encabezado, menú de abajo, buscador, avisos de cambios de guardia y copia del rol
capa+=open('herramientas/mejoras.html',encoding='utf-8').read()
k=s.rindex('<script>')
s=s[:k]+capa+s[k:]
# cargar.html usa funciones internas del app: se le prestan al final del bloque principal
z=s.rindex('</script>');z=s[:z].rstrip().rindex('})();')
s=s[:z]+"window.R=R;window.lector=lector;window.RH=RH;window.nom=nom;window.corto=corto;window.fechaDia=fechaDia;window.rhNom=rhNom;window.suscribirMes=suscribirMes;window.pintarRol=pintarRol;window.pintarEditor=pintarEditor;\n"+s[z:]
open('index.html','w',encoding='utf-8').write(s)
print(len(s))
