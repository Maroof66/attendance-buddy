import { Webhook } from "https://esm.sh/standardwebhooks@1.0.0";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  let failureStage = "request";
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const raw = await req.text();
    failureStage = "read_payload";
    const secret = Deno.env.get("SEND_EMAIL_HOOK_SECRET");
    const apiKey = Deno.env.get("SENDLIBERTY_API_KEY");
    const projectRef = Deno.env.get("PROJECT_ATTENDANCE_BUDDY");
    const from = Deno.env.get("SENDLIBERTY_FROM_EMAIL");
    if (!secret || !apiKey || !projectRef || !from) {
      throw new Error("Missing required function secrets");
    }

    failureStage = "verify_signature";
    const webhook = new Webhook(secret.replace(/^v1,whsec_/, ""));
    const event = webhook.verify(raw, Object.fromEntries(req.headers)) as {
      user: { email?: string };
      email_data: {
        token_hash?: string;
        email_action_type: string;
        redirect_to?: string;
        site_url?: string;
      };
    };

    failureStage = "validate_payload";
    const email = event.user?.email;
    const data = event.email_data;
    if (!email || !data?.token_hash || !data?.email_action_type) {
      throw new Error("Hook payload is missing email or verification data");
    }

    const verifyUrl = new URL(`https://${projectRef}.supabase.co/auth/v1/verify`);
    verifyUrl.searchParams.set("token", data.token_hash);
    verifyUrl.searchParams.set("type", data.email_action_type);
    if (data.redirect_to) verifyUrl.searchParams.set("redirect_to", data.redirect_to);

    const action = data.email_action_type;
    const subject = action === "recovery"
      ? "Reset your Attendance Buddy password"
      : action === "signup"
      ? "Confirm your Attendance Buddy account"
      : "Attendance Buddy account verification";
    const heading = action === "recovery"
      ? "Reset your password"
      : action === "signup"
      ? "Verify your email address"
      : "Verify your email";

    const link = verifyUrl.toString();
    const html = `<!doctype html><html><body style="font-family:Arial,sans-serif;color:#172033;line-height:1.6">
      <div style="max-width:560px;margin:32px auto;padding:28px;border:1px solid #e5e7eb;border-radius:14px">
      <h2>${heading}</h2><p>Use the button below to continue to Attendance Buddy.</p>
      <p><a href="${link}" style="display:inline-block;padding:12px 20px;background:#2563eb;color:#fff;text-decoration:none;border-radius:8px">Continue</a></p>
      <p>If the button doesn't work, copy this link into your browser:</p><p style="word-break:break-all">${link}</p>
      <p>If you didn't request this email, you can ignore it.</p></div></body></html>`;

    failureStage = "sendliberty_request";
    const response = await fetch("https://sendliberty.com/api/send", {
      method: "POST",
      headers: { "Authorization": `Bearer ${apiKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({ from, to: email, subject, html, text: `${heading}: ${link}` }),
    });
    if (!response.ok) throw new Error(`Sendliberty returned HTTP ${response.status}`);
    return json({});
  } catch (error) {
    console.error("send-auth-email hook failed", { stage: failureStage, error: error instanceof Error ? error.message : "Unknown error" });
    return json({ error: { http_code: 500, message: "Email delivery failed. Please try again later." } }, 500);
  }
});