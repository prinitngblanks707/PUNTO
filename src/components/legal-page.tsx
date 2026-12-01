import { Link } from "@tanstack/react-router";
import { useSettings } from "@/hooks/use-app-data";
import { contactLink } from "@/lib/public-settings";
import { legalInformation } from "@/lib/legal-settings";

export function LegalPage({ kind }: { kind: "terms" | "privacy" | "cookies" }) {
  const { data, isLoading, isError } = useSettings();
  const legal = legalInformation(data);
  const contact = contactLink(data);
  const title =
    kind === "terms"
      ? "Condiciones de uso"
      : kind === "privacy"
        ? "Política de privacidad"
        : "Cookies y almacenamiento";
  return (
    <main className="mx-auto min-h-screen w-full max-w-3xl space-y-6 px-5 py-12">
      <Link to="/" className="text-sm text-primary">
        ← Volver a Punto
      </Link>
      <h1 className="text-3xl font-bold">{title}</h1>
      <p className="text-xs text-muted-foreground">
        Versión del 3 de noviembre de 2026 · Guatemala
      </p>
      <div className="space-y-7 text-sm leading-relaxed">
        <section>
          <h2 className="mb-2 text-lg font-bold">Operador y contacto</h2>
          {isLoading ? (
            <p role="status">Cargando información del operador…</p>
          ) : isError ? (
            <p role="alert">
              No se pudo consultar la información del operador. Intenta nuevamente más tarde.
            </p>
          ) : (
            <dl className="space-y-2 break-words">
              {[
                ["Identidad legal del operador", legal.operator],
                ["NIT", legal.nit],
                ["Dirección para notificaciones", legal.address],
                ["Correo de privacidad y reclamos", legal.email],
              ].map(([label, value]) => (
                <div key={label}>
                  <dt className="font-semibold">{label}</dt>
                  <dd className="whitespace-pre-line">
                    {value || "Pendiente de publicación por el operador."}
                  </dd>
                </div>
              ))}
            </dl>
          )}
          {contact ? (
            <a href={contact} target="_blank" rel="noreferrer" className="text-primary underline">
              Contactar a Punto
            </a>
          ) : null}
        </section>
        {kind === "terms" ? (
          <>
            <section>
              <h2 className="mb-2 text-lg font-bold">Servicio y cuentas</h2>
              <p>
                Punto permite a negocios emitir tarjetas de lealtad y a sus clientes acumular
                puntos. Las empresas ingresan con correo y contraseña, deben proporcionar
                información correcta y necesitan aprobación para activar su programa. No deben
                utilizar la plataforma para actividades ilícitas, suplantaciones o acceso a datos de
                otros negocios.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Puntos y premios</h2>
              <p>
                Cada negocio establece el número de puntos y el premio. Una tarjeta puede recibir un
                punto cada 24 horas. El negocio emisor administra los beneficios y atiende reclamos
                sobre sus premios; Punto no sustituye sus obligaciones. Las tarjetas no son dinero,
                cuentas bancarias ni un servicio de pagos. El negocio puede reiniciar o eliminar
                tarjetas, respetando los derechos del cliente y sin desconocer arbitrariamente
                beneficios ofrecidos.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Costos, impuestos y cobros</h2>
              <p className="whitespace-pre-line break-words">
                {isLoading
                  ? "Cargando costos…"
                  : isError
                    ? "No se pudieron consultar los costos publicados."
                    : legal.costs ||
                      "Los costos, impuestos y periodicidad de cobro están pendientes de publicación. Solicita una cotización completa antes de contratar; el registro no autoriza por sí mismo ningún cobro."}
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Condiciones comerciales</h2>
              <p className="whitespace-pre-line break-words">
                {isLoading
                  ? "Cargando condiciones comerciales…"
                  : isError
                    ? "No se pudieron consultar las condiciones comerciales publicadas."
                    : legal.commercialTerms ||
                      "Las condiciones de contratación, renovación, cancelación y reembolsos están pendientes de publicación por el operador."}
              </p>
              <p className="mt-2">
                Cualquier contratación debe informar previamente el precio total, impuestos,
                renovación, cancelación y condiciones de reembolso aplicables. Estas condiciones no
                limitan derechos irrenunciables de consumidores.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Imágenes y contenido</h2>
              <p>
                Solo agrega logotipos y diseños que tengas derecho a utilizar. Las imágenes por
                enlace se cargan desde el proveedor externo indicado y pueden dejar de estar
                disponibles si cambia el enlace. Está prohibido publicar contenido ilícito o datos
                personales de terceros sin autorización.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Disponibilidad y solicitudes</h2>
              <p>
                El servicio puede sufrir interrupciones. No se garantiza acceso permanente ni
                resultados comerciales. Para corregir datos, solicitar eliminación o presentar
                reclamos, contacta al negocio emisor o a Punto. El panel permite a la empresa
                eliminar tarjetas, pero no incluye un botón para eliminar su cuenta de acceso; esa
                eliminación debe solicitarse al operador. No se excluyen responsabilidades que la
                ley no permita excluir.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Ámbito y modificaciones</h2>
              <p>
                Estas condiciones se orientan al uso en Guatemala. Si el servicio se ofrece en otros
                países, pueden aplicarse obligaciones adicionales. Los cambios materiales deben
                comunicarse antes de aplicarse y no eliminar derechos ya adquiridos.
              </p>
            </section>
          </>
        ) : kind === "privacy" ? (
          <>
            <section>
              <h2 className="mb-2 text-lg font-bold">Qué datos se usan</h2>
              <p>
                De negocios: nombre comercial y legal, correo, teléfono, dirección, web, logotipo y
                configuración del programa. De clientes: nombre, correo y/o teléfono proporcionados,
                identificador de tarjeta, puntos, premios registrados y fechas de creación y
                escaneo. Las empresas proporcionan su correo para crear la cuenta; no accedemos
                automáticamente a la agenda completa del teléfono.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Finalidad y consentimiento</h2>
              <p>
                Usamos los datos para crear y recordar tu tarjeta, gestionar puntos y premios,
                autenticar cuentas y atender solicitudes. El negocio emisor y los administradores
                autorizados de Punto pueden consultar los datos de la tarjeta. Crear una tarjeta no
                autoriza publicidad, mensajes promocionales ni venta de datos. Cualquier uso
                promocional requiere una autorización separada. Las nuevas tarjetas registran fecha
                y versión de aceptación; las anteriores pueden no tener ese registro.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Enlaces de tarjetas y contacto</h2>
              <p>
                El enlace único funciona como llave de acceso: quien lo tenga puede ver el nombre y
                los puntos de esa tarjeta. No lo publiques. El correo y teléfono del cliente no
                aparecen en esa pantalla pública. El acceso para administrar clientes está limitado
                al negocio emisor y administradores autorizados. Guardar el contacto de un negocio
                abre un archivo de contacto; tu dispositivo decide la confirmación final y esa
                opción no autoriza tratamiento promocional.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Proveedores y transferencias</h2>
              <p>
                El servicio utiliza Supabase para base de datos, autenticación y almacenamiento, y
                GitHub Pages para alojar la web (puede recibir tu dirección IP); Google Fonts para
                tipografías y WhatsApp cuando eliges contactarnos. Las imágenes mediante URL se
                solicitan al alojamiento indicado por quien las agrega, que puede recibir tu
                dirección IP y datos técnicos del navegador. Estos proveedores pueden tratar datos
                fuera de Guatemala conforme a sus propias políticas. El operador debe verificar sus
                contratos, ubicaciones y garantías antes de ampliar el servicio.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Conservación y seguridad</h2>
              <p>
                Las tarjetas y su historial se mantienen mientras existen en el programa; el negocio
                puede eliminarlos. No se ha definido un plazo automático de depuración ni el plazo
                de retención de copias de seguridad. El operador debe publicar esos plazos.
                Aplicamos controles de acceso, pero ningún sistema garantiza seguridad absoluta.
                Borrar el almacenamiento de tu navegador no elimina los datos alojados.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Solicitudes, menores y cambios</h2>
              <p>
                Puedes solicitar acceso, corrección, eliminación o retirar tu consentimiento
                contactando al negocio o al operador. Se verificará tu identidad sin pedir
                información innecesaria. Retirar el consentimiento puede impedir continuar con la
                tarjeta. No proporciones datos sensibles ni datos de menores sin intervención de su
                representante cuando corresponda. Los cambios materiales de uso de datos requieren
                informar al usuario y obtener una nueva autorización cuando sea necesaria.
              </p>
            </section>
          </>
        ) : (
          <>
            <section>
              <h2 className="mb-2 text-lg font-bold">Almacenamiento necesario</h2>
              <p>
                Usamos almacenamiento del navegador para la sesión de acceso, relacionar tarjetas
                con negocios (punto_card_), el proceso temporal de creación (punto_join_pending), el
                tema claro/oscuro (punto_theme) y recordar que viste este aviso
                (punto_storage_notice). La sesión de autenticación puede utilizar almacenamiento
                local o cookies técnicas según el entorno.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Duración y terceros</h2>
              <p>
                La asociación de tarjetas, el tema y el aviso permanecen hasta que los elimines del
                navegador; la creación pendiente dura durante la sesión de pestaña. Las credenciales
                de acceso se renuevan y se eliminan al cerrar sesión. Google Fonts y WhatsApp pueden
                aplicar sus propios avisos cuando visitas sus servicios. Google Fonts e imágenes
                externas reciben solicitudes técnicas; no deben confundirse con cookies
                publicitarias de Punto.
              </p>
            </section>
            <section>
              <h2 className="mb-2 text-lg font-bold">Tus opciones</h2>
              <p>
                Punto no activa herramientas opcionales de publicidad o analítica. «Entendido» solo
                cierra el aviso, no es consentimiento publicitario. Puedes eliminar o bloquear
                cookies y almacenamiento desde los ajustes de tu navegador; perderás la sesión y la
                asociación local con tus tarjetas. Conserva tu enlace antes de hacerlo. Si se
                incorporan herramientas opcionales, deberán permanecer desactivadas hasta que el
                usuario elija aceptarlas y podrá retirar su elección.
              </p>
            </section>
          </>
        )}
        <p className="border-t border-border pt-5 text-xs text-muted-foreground">
          Estos avisos describen el funcionamiento actual. Su publicación no constituye una
          certificación legal; la identidad del operador, contratos, plazos y condiciones
          comerciales requieren validación antes de contratar el servicio.
        </p>
      </div>
    </main>
  );
}
