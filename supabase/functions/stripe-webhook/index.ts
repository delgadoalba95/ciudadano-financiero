// Webhook de Stripe: da el alta en cuanto alguien paga.
// ---------------------------------------------------------------------------
// Esta función vive en el panel de Supabase (Edge Functions). Esta copia está
// en el repositorio solo para tenerla versionada y poder leerla sin entrar.
//
// Lo único que hace es comprobar que el aviso viene de Stripe de verdad y
// pasárselo entero a la función alta_por_stripe de la base de datos, que es
// donde está toda la lógica. Así se puede probar en SQL sin tocar esto.
//
// Secreto que hay que configurar a mano en Supabase:
//   STRIPE_WEBHOOK_SECRET  (el whsec_... que da Stripe al crear el endpoint)
// SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY ya los pone Supabase solo.
//
// IMPORTANTE: hay que desplegarla con "Verify JWT" desactivado. Stripe no
// manda un token de Supabase; quien autentica aquí es la firma de Stripe.

const SECRETO      = Deno.env.get("STRIPE_WEBHOOK_SECRET") ?? "";
const URL_SUPABASE = Deno.env.get("SUPABASE_URL") ?? "";
const CLAVE        = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

// Cinco minutos, que es lo que recomienda Stripe. Evita que alguien reenvíe
// un aviso antiguo que grabó por el camino.
const MARGEN_SEGUNDOS = 300;

function iguales(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diferencia = 0;
  for (let i = 0; i < a.length; i++) diferencia |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diferencia === 0;
}

async function firmaValida(cuerpo: string, cabecera: string): Promise<boolean> {
  if (!SECRETO || !cabecera) return false;

  let t = "";
  const firmas: string[] = [];
  for (const trozo of cabecera.split(",")) {
    const [clave, valor] = trozo.trim().split("=");
    if (clave === "t") t = valor;
    if (clave === "v1" && valor) firmas.push(valor);
  }
  if (!t || firmas.length === 0) return false;

  const edad = Math.abs(Math.floor(Date.now() / 1000) - Number(t));
  if (!Number.isFinite(edad) || edad > MARGEN_SEGUNDOS) return false;

  const codificador = new TextEncoder();
  const llave = await crypto.subtle.importKey(
    "raw", codificador.encode(SECRETO),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const bytes = await crypto.subtle.sign("HMAC", llave, codificador.encode(`${t}.${cuerpo}`));
  const esperada = Array.from(new Uint8Array(bytes))
    .map((b) => b.toString(16).padStart(2, "0")).join("");

  return firmas.some((f) => iguales(f, esperada));
}

Deno.serve(async (peticion) => {
  if (peticion.method !== "POST") {
    return new Response("Solo POST", { status: 405 });
  }

  // El cuerpo se lee en crudo: la firma se calcula sobre el texto exacto,
  // así que no se puede parsear antes de comprobarla.
  const cuerpo = await peticion.text();
  const cabecera = peticion.headers.get("stripe-signature") ?? "";

  if (!await firmaValida(cuerpo, cabecera)) {
    console.error("Firma de Stripe no válida");
    return new Response("Firma no válida", { status: 400 });
  }

  let evento: unknown;
  try {
    evento = JSON.parse(cuerpo);
  } catch {
    return new Response("Cuerpo no es JSON", { status: 400 });
  }

  const respuesta = await fetch(`${URL_SUPABASE}/rest/v1/rpc/alta_por_stripe`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "apikey": CLAVE,
      "Authorization": `Bearer ${CLAVE}`,
    },
    body: JSON.stringify({ p_evento: evento }),
  });

  const texto = await respuesta.text();

  if (!respuesta.ok) {
    // Se devuelve un error para que Stripe lo reintente: si la base de datos
    // estaba caída un momento, la venta no se pierde.
    console.error("alta_por_stripe falló:", respuesta.status, texto);
    return new Response(texto, { status: 500 });
  }

  console.log("alta_por_stripe:", texto);
  return new Response(texto, { status: 200 });
});
