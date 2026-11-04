import { useState } from "react";
import { Link, useNavigate } from "@/lib/rr-compat";
import { motion } from "framer-motion";
import { Coins, Eye, EyeOff, Mail, ArrowRight, Loader2, CheckCircle2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from "@/components/ui/card";
import { supabase } from "@/integrations/supabase/client";
import { callAppFunction } from "@/lib/app-functions";
import { useToast } from "@/hooks/use-toast";
import { z } from "zod";

const emailSchema = z.object({
  email: z.string().email("Please enter a valid email"),
});

// Which panel the reset request came from. Read after the password is reset to
// send the user back to the right sign-in page.
export const RESET_INTENT_KEY = "password-reset-intent";

// The email the code-based reset was requested for; /reset-password reads it.
export const RESET_EMAIL_KEY = "password-reset-email";

export default function ForgotPassword() {
  const [email, setEmail] = useState("");
  const [errors, setErrors] = useState<{ email?: string }>({});
  const [isLoading, setIsLoading] = useState(false);
  const [sent, setSent] = useState(false);
  const navigate = useNavigate();
  const { toast } = useToast();

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setErrors({});

    const result = emailSchema.safeParse({ email });
    if (!result.success) {
      setErrors({ email: result.error.errors[0]?.message });
      return;
    }

    setIsLoading(true);
    try {
      // Preferred path: 6-digit code delivered through the admin-panel SMTP.
      try {
        await callAppFunction("/api/public/auth/password-reset-request", { email });
        sessionStorage.setItem(RESET_EMAIL_KEY, email);
        navigate("/reset-password");
        return;
      } catch (err) {
        const code = err instanceof Error ? err.message : "";
        const fallbackReasons = [
          "email_not_configured",
          "send_failed",
          "server_not_configured",
          "too_many_requests",
        ];
        if (!fallbackReasons.includes(code)) throw err;
        if (code === "too_many_requests") {
          toast({
            variant: "destructive",
            title: "Too many requests",
            description: "Please wait a little before requesting another code.",
          });
          return;
        }
        // Email service not configured yet: fall back to the platform link.
        const { error } = await supabase.auth.resetPasswordForEmail(email, {
          redirectTo: `${window.location.origin}/reset-password`,
        });
        if (error) throw error;
        sessionStorage.removeItem(RESET_EMAIL_KEY);
        setSent(true);
      }
    } catch (err: any) {
      toast({
        variant: "destructive",
        title: "Could not send reset email",
        description: err?.message || "Please try again in a moment.",
      });
    } finally {
      setIsLoading(false);
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center p-4 relative overflow-hidden">
      <div className="absolute inset-0 bg-background pointer-events-none" />
      <div
        className="absolute inset-0 opacity-30 pointer-events-none"
        style={{
          backgroundImage: `radial-gradient(ellipse at 30% 20%, hsl(330 90% 60% / 0.15) 0%, transparent 50%),
                            radial-gradient(ellipse at 70% 80%, hsl(180 80% 50% / 0.1) 0%, transparent 40%)`,
        }}
      />

      <motion.div
        initial={{ opacity: 0, y: 20 }}
        animate={{ opacity: 1, y: 0 }}
        className="w-full max-w-md relative z-10"
      >
        <Link to="/" className="flex items-center justify-center gap-2 mb-8">
          <div className="w-12 h-12 rounded-xl bg-gradient-to-br from-primary to-accent flex items-center justify-center">
            <Coins className="w-6 h-6 text-primary-foreground" />
          </div>
          <span className="text-2xl font-bold">TrendUp</span>
        </Link>

        <Card variant="glass">
          <CardHeader className="text-center">
            <CardTitle className="text-2xl">Reset your password</CardTitle>
            <CardDescription>
              Enter your email and we'll send you a code to set a new password.
            </CardDescription>
          </CardHeader>
          <CardContent>
            {sent ? (
              <div className="space-y-4 text-center">
                <CheckCircle2 className="w-10 h-10 mx-auto text-emerald-500" />
                <p className="text-sm text-muted-foreground">
                  If an account exists for <span className="font-medium text-foreground">{email}</span>,
                  a password reset link is on its way. Check your inbox (and spam folder).
                </p>
                <Button variant="outline" className="w-full" onClick={() => navigate("/login")}>
                  Back to sign in
                </Button>
              </div>
            ) : (
              <form onSubmit={handleSubmit} className="space-y-4">
                <div className="space-y-2">
                  <Label htmlFor="email">Email</Label>
                  <div className="relative">
                    <Mail className="absolute left-3 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
                    <Input
                      id="email"
                      type="email"
                      placeholder="Enter your email"
                      className="pl-10"
                      value={email}
                      onChange={(e) => setEmail(e.target.value)}
                    />
                  </div>
                  {errors.email && <p className="text-sm text-destructive">{errors.email}</p>}
                </div>

                <Button variant="gradient" className="w-full" size="lg" type="submit" disabled={isLoading}>
                  {isLoading ? (
                    <>
                      <Loader2 className="w-5 h-5 animate-spin mr-2" />
                      Sending...
                    </>
                  ) : (
                    <>
                      Send reset code
                      <ArrowRight className="w-5 h-5" />
                    </>
                  )}
                </Button>

                <p className="text-center text-sm text-muted-foreground">
                  Remembered it?{" "}
                  <Link to="/login" className="text-primary hover:underline font-medium">
                    Back to sign in
                  </Link>
                </p>
              </form>
            )}
          </CardContent>
        </Card>
      </motion.div>
    </div>
  );
}
