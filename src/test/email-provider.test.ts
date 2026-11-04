import { describe, expect, it } from "vitest";
import { detectProvider } from "@/lib/server/email";

// The email service must route each provider's API key to the right provider,
// falling back to Brevo (the admin panel's historical default).
describe("detectProvider", () => {
  const base = {
    id: "x",
    host: null,
    port: null,
    username: null,
    from_name: null,
    from_email: "noreply@trendup.com",
    is_enabled: true,
  };

  it("detects Brevo by key prefix", () => {
    expect(detectProvider({ ...base, smtp_password: "xkeysib-abc123" })).toBe("brevo");
  });

  it("detects SendGrid by key prefix", () => {
    expect(detectProvider({ ...base, smtp_password: "SG.abc123" })).toBe("sendgrid");
  });

  it("detects Resend by key prefix", () => {
    expect(detectProvider({ ...base, smtp_password: "re_abc123" })).toBe("resend");
  });

  it("detects Mailgun by key prefix", () => {
    expect(detectProvider({ ...base, smtp_password: "key-abc123" })).toBe("mailgun");
  });

  it("falls back to the host hint", () => {
    expect(detectProvider({ ...base, smtp_password: null, host: "smtp-relay.brevo.com" })).toBe("brevo");
    expect(detectProvider({ ...base, smtp_password: null, host: "smtp.mailgun.org" })).toBe("mailgun");
  });

  it("defaults to Brevo for an unrecognized key", () => {
    expect(detectProvider({ ...base, smtp_password: "unknown-key" })).toBe("brevo");
  });
});
