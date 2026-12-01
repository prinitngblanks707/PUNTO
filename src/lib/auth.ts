import { supabase } from "@/integrations/supabase/client";

export const MIN_PASSWORD_LENGTH = 8;

/** URL de la pantalla /auth de esta web (destino de los enlaces de los correos de Supabase). */
export function authUrl() {
  return new URL(`${import.meta.env.BASE_URL}auth`, window.location.origin).href;
}

export function passwordProblem(password: string): string | null {
  if (password.length < MIN_PASSWORD_LENGTH)
    return `La contraseña debe tener al menos ${MIN_PASSWORD_LENGTH} caracteres.`;
  if (password.length > 72) return "La contraseña es demasiado larga (máximo 72).";
  return null;
}

/** Crea la cuenta. Si Supabase exige confirmar el correo, `needsConfirmation` es true. */
export async function signUpWithEmail(email: string, password: string) {
  const { data, error } = await supabase.auth.signUp({
    email: email.trim(),
    password,
    options: { emailRedirectTo: authUrl(), data: { accepted_terms: true } },
  });
  return { error, needsConfirmation: !error && !data.session };
}

export async function signInWithEmail(email: string, password: string) {
  const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password });
  return { error };
}

export async function requestPasswordReset(email: string) {
  const { error } = await supabase.auth.resetPasswordForEmail(email.trim(), {
    redirectTo: authUrl(),
  });
  return { error };
}

export async function updatePassword(password: string) {
  const { error } = await supabase.auth.updateUser({ password });
  return { error };
}
