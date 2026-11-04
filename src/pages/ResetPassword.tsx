import { useEffect, useState } from "react";
import { Link, useNavigate } from "@/lib/rr-compat";
import { motion } from "framer-motion";
import { Coins, Eye, EyeOff, Lock, Loader2, ShieldAlert, CheckCircle2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from "@/components/ui/card";
import { supabase } from "@/integrations/supabase/client";
import { callAppFunction } from "@/lib/app-functions";
import { useToast } from "@/hooks/use-toast";
import { RESET_INTENT_KEY, RESET_EMAIL_KEY } from "./ForgotPassword";

// Two modes:
//  - code mode: the user asked for a reset code via the app's email service
//    (sessionStorage 'password-reset-email' is set) — enter code + new password.
//  - link mode: the platform recovery link dropped the user here with a session
//    in the URL hash; the Supabase client consumes it automatically, so poll a
//    few times before giving up.
export default function ResetPassword() {
  // Read the stored email after mount — reading it in the initializer would
  // hydration-mismatch (the server render has no sessionStorage).
  const [resetEmail, setResetEmail] = useState("");
  useEffect(() => {
    setResetEmail(sessionStorage.getItem(RESET_EMAIL_KEY) || "");
  }, []);
  const isCodeMode = !!resetEmail;

  const [code, setCode] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [password, setPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [errors, setErrors] = useState<{
    code?: string;
    password?: string;
    confirmPassword?: string;
  }>({});
  const [checking, setChecking] = useState(true);
  const [hasSession, setHasSession] = useState(false);
  const [isLoading, setIsLoading] = useState(false);
  const [done, setDone] = useState(false);
  const navigate = useNavigate();
  const { toast } = useToast();

  useEffect(() => {
    if (isCodeMode) return;
    let cancelled = false;
    const attempts = [0, 500, 1000, 2000, 4000];
    (async () => {
      for (const delay of attempts) {
        await new Promise((r) => setTimeout(r, delay));
        if (cancelled) return;
        const { data } = await supabase.auth.getUser();
        if (data?.user) {
          setHasSession(true);
          setChecking(false);
          return;
        }
      }
      if (!cancelled) setChecking(false);
    })();
    return () => {
      cancelled = true;
    };
  }, [isCodeMode]);

  const navigateAfterReset = () => {
    sessionStorage.removeItem(RESET_EMAIL_KEY);
    const toAdmin = sessionStorage.getItem(RESET_INTENT_KEY) === "admin";
    sessionStorage.removeItem(RESET_INTENT_KEY);
    setTimeout(() => navigate(toAdmin ? "/baki/stage/admin/login" : "/login"), 1500);
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setErrors({});

    if (isCodeMode && !/^\d{6}$/.test(code)) {
      setErrors({ code: "Enter the 6-digit code from your email" });
      return;
    }
    if (password.length < 6) {
      setErrors({ password: "Password must be at least 6 characters" });
      return;
    }
    if (password !== confirmPassword) {
      setErrors({ confirmPassword: "Passwords do not match" });
      return;
    }

    setIsLoading(true);
    try {
      if (isCodeMode) {
        await callAppFunction("/api/public/auth/password-reset-confirm", {
          email: resetEmail,
          code,
          password,
        });
        setDone(true);
        toast({
          title: "Password updated",
          description: "You can now sign in with your new password.",
        });
        navigateAfterReset();
        return;
      }

      const { error } = await supabase.auth.updateUser({ password });
      if (error) throw error;
      setDone(true);
      toast({
        title: "Password updated",
        description: "You can now sign in with your new password.",
      });
      navigateAfterReset();
    } catch (err: any) {
      const msg = err?.message || "";
      toast({
        variant: "destructive",
        title: "Could not update password",
        description:
          msg === "invalid_or_expired_code"
            ? "That code is invalid or has expired. Please request a new one."
            : msg || "The link may have expired. Please request a new one.",
      });
    } finally {
      setIsLoading(false);
    }
  };

  const body = () => {
    if (!isCodeMode && checking) {
      return (
        <div className="flex items-center justify-center py-8">
          <Loader2 className="w-6 h-6 animate-spin text-muted-foreground" />
        </div>
      );
    }
    if (!isCodeMode && !checking && !hasSession) {
      return (
        <div className="space-y-4 text-center">
          <ShieldAlert className="w-10 h-10 mx-auto text-amber-500" />
          <p className="text-sm text-muted-foreground">
            This reset link is invalid or has expired. Please request a new one.
          </p>
          <Button variant="outline" className="w-full" onClick={() => navigate("/forgot-password")}>
            Request a new link
          </Button>
        </div>
      );
    }
    if (done) {
      return (
        <div className="space-y-4 text-center">
          <CheckCircle2 className="w-10 h-10 mx-auto text-emerald-500" />
          <p className="text-sm text-muted-foreground">Password updated. Redirecting to sign in…</p>
        </div>
      );
    }
    return (
      <form onSubmit={handleSubmit} className="space-y-4">
        {isCodeMode && (
          <div className="space-y-2">
            <Label htmlFor="code">Verification code</Label>
            <Input
              id="code"
              inputMode="numeric"
              maxLength={6}
              placeholder="6-digit code"
              className="text-center tracking-[0.5em] font-mono"
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/\D/g, ""))}
            />
            <p className="text-xs text-muted-foreground">
              Sent to <span className="font-medium">{resetEmail}</span>. The code expires in 20 minutes.
            </p>
            {errors.code && <p className="text-sm text-destructive">{errors.code}</p>}
          </div>
        )}

        <div className="space-y-2">
          <Label htmlFor="password">New password</Label>
          <div className="relative">
            <Lock className="absolute left-3 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
            <Input
              id="password"
              type={showPassword ? "text" : "password"}
              placeholder="At least 6 characters"
              className="pl-10 pr-10"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
            />
            <button
              type="button"
              aria-label={showPassword ? "Hide password" : "Show password"}
              onClick={() => setShowPassword((v) => !v)}
              className="absolute right-3 top-1/2 -translate-y-1/2 text-xs text-muted-foreground hover:text-foreground"
            >
              {showPassword ? "Hide" : "Show"}
            </button>
          </div>
          {errors.password && <p className="text-sm text-destructive">{errors.password}</p>}
        </div>

        <div className="space-y-2">
          <Label htmlFor="confirm">Confirm password</Label>
          <Input
            id="confirm"
            type={showPassword ? "text" : "password"}
            placeholder="Repeat the password"
            value={confirmPassword}
            onChange={(e) => setConfirmPassword(e.target.value)}
          />
          {errors.confirmPassword && (
            <p className="text-sm text-destructive">{errors.confirmPassword}</p>
          )}
        </div>

        <Button variant="gradient" className="w-full" size="lg" type="submit" disabled={isLoading}>
          {isLoading ? (
            <>
              <Loader2 className="w-5 h-5 animate-spin mr-2" />
              Updating...
            </>
          ) : (
            "Update password"
          )}
        </Button>
      </form>
    );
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
            <CardTitle className="text-2xl">Set a new password</CardTitle>
            <CardDescription>Choose a strong password for your account.</CardDescription>
          </CardHeader>
          <CardContent>{body()}</CardContent>
        </Card>
      </motion.div>
    </div>
  );
}
