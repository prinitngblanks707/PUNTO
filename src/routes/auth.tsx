import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { useEffect, useState } from "react";
import { toast } from "sonner";
import { Loader2 } from "lucide-react";
import {
  passwordProblem,
  requestPasswordReset,
  signInWithEmail,
  signUpWithEmail,
  updatePassword,
} from "@/lib/auth";
import { supabase } from "@/integrations/supabase/client";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import { SupportFab } from "@/components/support-fab";
import { useSettings } from "@/hooks/use-app-data";
import { useSession } from "@/hooks/use-session";
import { whatsappLink } from "@/lib/format";
import { CustomerMascot } from "@/components/customer-mascot";

export const Route = createFileRoute("/auth")({
  staticData: { sitemap: false },
  head: () => ({
    meta: [
      { title: "Ingresar — Punto" },
      {
        name: "description",
        content: "Crea tu cuenta de empresa con tu correo y empieza tu programa de lealtad.",
      },
      { property: "og:title", content: "Ingresar — Punto" },
      { property: "og:description", content: "Accede con tu correo a tu panel de lealtad." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
    ],
  }),
  component: AuthPage,
});

type Mode = "signin" | "signup" | "forgot" | "recovery";

function AuthPage() {
  const navigate = useNavigate();
  const { user } = useSession();
  const { data: settings } = useSettings();
  const [mode, setMode] = useState<Mode>("signin");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [accepted, setAccepted] = useState(false);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);

  // Enlace de "olvidé mi contraseña": Supabase abre una sesión temporal de recuperación.
  useEffect(() => {
    const { data } = supabase.auth.onAuthStateChange((event) => {
      if (event === "PASSWORD_RECOVERY") setMode("recovery");
    });
    return () => data.subscription.unsubscribe();
  }, []);

  useEffect(() => {
    if (user && mode !== "recovery") navigate({ to: "/panel", replace: true });
  }, [user, mode, navigate]);

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    setNotice(null);
    if (!email.includes("@") && mode !== "recovery") {
      toast.error("Escribe un correo válido.");
      return;
    }
    if (mode === "signup" && !accepted) {
      toast.error("Debes aceptar los términos y condiciones para continuar.");
      return;
    }
    if (mode !== "forgot") {
      const problem = passwordProblem(password);
      if (problem && mode !== "signin") {
        toast.error(problem);
        return;
      }
    }
    setBusy(true);
    try {
      if (mode === "signin") {
        const { error } = await signInWithEmail(email, password);
        if (error) toast.error("Correo o contraseña incorrectos, o el correo no está confirmado.");
      } else if (mode === "signup") {
        const { error, needsConfirmation } = await signUpWithEmail(email, password);
        if (error) toast.error("No pudimos crear la cuenta. Revisa los datos e intenta de nuevo.");
        else if (needsConfirmation)
          setNotice(
            "Te enviamos un correo. Abre el enlace para confirmar tu cuenta y luego ingresa.",
          );
      } else if (mode === "forgot") {
        await requestPasswordReset(email);
        // Mismo mensaje exista o no la cuenta (evita revelar qué correos están registrados).
        setNotice(
          "Si el correo está registrado, recibirás un enlace para restablecer tu contraseña.",
        );
      } else {
        const { error } = await updatePassword(password);
        if (error) toast.error("No pudimos cambiar la contraseña. Pide un enlace nuevo.");
        else {
          toast.success("Contraseña actualizada.");
          setMode("signin");
          navigate({ to: "/panel", replace: true });
        }
      }
    } finally {
      setBusy(false);
    }
  }

  const whatsapp = settings?.["support_whatsapp"];
  const field = "border-primary-foreground/25 bg-primary-foreground/10 text-primary-foreground";

  return (
    <main className="flex min-h-screen items-center justify-center bg-primary px-4 py-6 sm:px-6">
      <div className="violet-stage relative w-full max-w-md overflow-hidden rounded-[2rem] border border-primary-foreground/20 p-6 shadow-2xl sm:p-8">
        <Link to="/" className="text-sm text-primary-foreground/70 hover:text-primary-foreground">
          ← Volver
        </Link>
        <div className="mx-auto mt-5 w-fit">
          <CustomerMascot seed="punto-acceso" size="lg" />
        </div>
        <h1 className="mt-4 text-center text-3xl font-bold">Ingresa a Punto</h1>
        <p className="mt-2 text-center text-sm text-primary-foreground/70">
          {mode === "recovery"
            ? "Elige tu nueva contraseña."
            : mode === "forgot"
              ? "Te enviaremos un enlace para restablecerla."
              : "Entra o crea tu cuenta de empresa con tu correo."}
        </p>

        {settings?.["usage_cost_notice"] ? (
          <div className="mt-6 rounded-2xl border border-primary-foreground/15 bg-primary-foreground/10 p-4 text-xs text-primary-foreground/70 backdrop-blur-xl">
            {settings["usage_cost_notice"]}
          </div>
        ) : null}

        <form className="mt-6 space-y-4" onSubmit={submit} noValidate>
          {mode !== "recovery" ? (
            <div className="space-y-2">
              <Label htmlFor="auth-email">Correo</Label>
              <Input
                id="auth-email"
                type="email"
                value={email}
                maxLength={255}
                autoComplete="email"
                className={field}
                onChange={(e) => setEmail(e.target.value)}
              />
            </div>
          ) : null}
          {mode !== "forgot" ? (
            <div className="space-y-2">
              <Label htmlFor="auth-password">
                {mode === "recovery" ? "Nueva contraseña" : "Contraseña"}
              </Label>
              <Input
                id="auth-password"
                type="password"
                value={password}
                maxLength={72}
                autoComplete={mode === "signin" ? "current-password" : "new-password"}
                className={field}
                onChange={(e) => setPassword(e.target.value)}
              />
              {mode !== "signin" ? (
                <p className="text-xs text-primary-foreground/60">Mínimo 8 caracteres.</p>
              ) : null}
            </div>
          ) : null}

          {mode === "signup" ? (
            <label className="flex cursor-pointer items-start gap-3 text-sm text-primary-foreground/75">
              <Checkbox
                checked={accepted}
                onCheckedChange={(value) => setAccepted(value === true)}
                className="mt-0.5"
              />
              <span>
                He leído y acepto los{" "}
                <Link
                  to="/terminos"
                  className="font-semibold text-primary-foreground underline-offset-4 hover:underline"
                >
                  términos y condiciones
                </Link>{" "}
                y he leído la{" "}
                <Link to="/privacidad" className="font-semibold underline">
                  política de privacidad
                </Link>
                .
              </span>
            </label>
          ) : null}

          {notice ? (
            <p role="status" className="rounded-2xl bg-primary-foreground/10 p-3 text-sm">
              {notice}
            </p>
          ) : null}

          <Button
            type="submit"
            className="w-full bg-card text-foreground shadow-xl hover:bg-card/90"
            size="lg"
            disabled={busy}
          >
            {busy ? <Loader2 className="mr-2 h-4 w-4 animate-spin" /> : null}
            {mode === "signin"
              ? "Ingresar"
              : mode === "signup"
                ? "Crear cuenta"
                : mode === "forgot"
                  ? "Enviar enlace"
                  : "Guardar contraseña"}
          </Button>
        </form>

        {mode !== "recovery" ? (
          <div className="mt-4 space-y-2 text-center text-sm text-primary-foreground/75">
            {mode === "signin" ? (
              <>
                <button
                  type="button"
                  className="underline"
                  onClick={() => {
                    setMode("signup");
                    setNotice(null);
                  }}
                >
                  Crear una cuenta nueva
                </button>
                <br />
                <button
                  type="button"
                  className="underline"
                  onClick={() => {
                    setMode("forgot");
                    setNotice(null);
                  }}
                >
                  Olvidé mi contraseña
                </button>
              </>
            ) : (
              <button
                type="button"
                className="underline"
                onClick={() => {
                  setMode("signin");
                  setNotice(null);
                }}
              >
                Ya tengo cuenta · Ingresar
              </button>
            )}
          </div>
        ) : null}

        {whatsapp ? (
          <p className="mt-6 text-center text-xs text-primary-foreground/65">
            ¿Necesitas ayuda?{" "}
            <a
              className="font-semibold text-primary-foreground underline-offset-4 hover:underline"
              href={whatsappLink(whatsapp, "Hola, necesito ayuda para registrarme en Punto.")}
              target="_blank"
              rel="noreferrer"
            >
              Escríbenos por WhatsApp
            </a>
          </p>
        ) : null}
      </div>
      <SupportFab />
    </main>
  );
}
