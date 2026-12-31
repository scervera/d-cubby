# Text messages for Events

When a guest accepts an invitation to an Event, D-cubby sends a code that confirms their mobile number or their email address. Texts go through a provider that you choose and pay: D-cubby works with **Telnyx**, **Twilio**, **Plivo** and **Brevo**. This guide is for the person who runs the server.

Texts are optional. Without them, guests confirm their email address instead, so outgoing email (SMTP) must be set up. With neither, an Event can't be published.

> **Events are off until you turn them on.** The installer asks about texts only while they're on. Run `dcubby reconfigure --specify`, choose **Events**, and answer **y** to turn them on: the text provider comes after the other Events settings.

**Start early.** In the US, a number must be registered or verified before it may text the public, and approval can take days or weeks. Do it well before your first Event.

## 1. Choose a provider

| Provider | A good fit if | US price per message part (December 2026) |
| --- | --- | --- |
| **Telnyx** | you want a low price and a simple setup | about $0.004 |
| **Twilio** | you want the most widely used service, or already have an account | about $0.008 |
| **Plivo** | you want another lower-cost option | about $0.008 |
| **Brevo** | you already send D-cubby's email through Brevo | prepaid SMS credits: see Brevo's pricing page |

Carrier fees, the monthly rent of the number and registration fees come on top. Prices change: check the provider's own pricing page. D-cubby's code text is short, so it is one part.

## 2. Choose a type of number (US)

- **Local number:** needs **10DLC registration**, which registers your organization (the "brand") and what you send (the "campaign").
- **Toll-free number:** needs **toll-free verification** instead. New requests need a business registration number, such as an EIN. Sole proprietors are exempt.

No EIN? Telnyx offers sole proprietor registration for local numbers, limited to one campaign, one number and low volume.

**Brevo** texts the US and Canada only from a **toll-free number** that Brevo registers for you; Brevo says approval can take 4 to 6 weeks, and texts to those countries don't go out until it's approved. The registration needs a business email address: Brevo refuses personal and free addresses.

Outside the US, ask your provider what your country requires.

## 3. Have this ready for the registration

- Your organization's legal name, address, website and registration number (the EIN in the US).
- The web addresses of your privacy policy and terms.
- What you send: one-time codes that confirm a guest's phone number.
- A sample message. D-cubby sends: `123456 is your code for Spring Picnic. It works for 10 minutes. Reply STOP to opt out.`
- How people agree to your texts: they enter their number on the Event's invitation page and tick a box that is only about texts.

D-cubby texts only guests who ticked that box. Invite people by email, by the Event's link or by its QR code, never by text.

## 4. Get the credentials

### Telnyx

1. Create an account at [telnyx.com](https://telnyx.com) and add a payment method.
2. Buy a number that can send SMS.
3. Under **Messaging**, add a messaging profile, and under **My Numbers**, assign the number to it.
4. Complete the 10DLC registration or toll-free verification for the number.
5. Create an **API key** and copy it straight away: it may be shown only once.

You need: the **API key** and the **number**.

### Twilio

1. Create an account at [twilio.com](https://www.twilio.com) and upgrade it from the trial.
2. Buy a number that can send SMS.
3. Complete the A2P 10DLC registration or toll-free verification.
4. In the console, create an **API key** and copy its secret straight away.

You need: the **Account SID** (starts with `AC`), the **API key SID** (`SK`) and its **secret**, and the **number** or a **Messaging Service SID** (`MG`).

### Plivo

1. Create an account at [plivo.com](https://www.plivo.com) and add a payment method.
2. Buy a number that can send SMS.
3. Complete the 10DLC registration or toll-free verification.
4. Copy the **Auth ID** and **Auth Token** from the console.

You need: the **Auth ID**, the **Auth Token** and the **number**.

### Brevo

1. Create an account at [brevo.com](https://www.brevo.com) and buy SMS credits.
2. For the US and Canada: request a **toll-free number** (Brevo's help center: "How to register for a toll-free number") and wait for its approval.
3. Under **SMTP & API**, open **API keys** and create an **API key**. This is not the **SMTP key** that D-cubby's email uses: Brevo shows both on the same page. Copy it straight away.
4. If you limit the key's permissions, leave it allowed to send transactional SMS. It needs nothing else.

You need: the **API key** and the **sender**: the toll-free number for the US and Canada (like `+18005550100`), or elsewhere a sender name of up to 11 letters and digits where the country allows one.

If D-cubby's email already goes through Brevo, the installer offers Brevo for texts too.

## 5. Add them to D-cubby

On the server:

```
dcubby reconfigure --specify
```

Choose **Events**, keep them on, press Enter to keep the other Events settings, then choose your provider and enter what it asks for. Numbers include the country code, like `+15551234567`. At the end it offers to send a test text: enter your own mobile number.

To test again later:

```
dcubby check --test-mobile +15551234567
```

**System status** (Settings, for owners and admins) shows whether texts are set up and which setting is missing, and its **Test** button checks the settings without sending a text.

The settings are kept in `.env`:

| Setting | Telnyx | Twilio | Plivo | Brevo |
| --- | --- | --- | --- | --- |
| `SMS_PROVIDER` | `telnyx` | `twilio` | `plivo` | `brevo` |
| `SMS_FROM` | number | number or Messaging Service SID | number | number or sender name |
| `SMS_ACCOUNT_ID` | not used | Account SID | Auth ID | not used |
| `SMS_API_KEY` | not used | API key SID | not used | not used |
| `SMS_API_SECRET` | API key | API key secret | Auth Token | API key (not the SMTP key) |
| `SMS_COUNTRY_CODES` | calling codes to text | | | |

**Countries.** D-cubby texts only US, Canadian and Caribbean numbers (`+1`) unless you list other calling codes, for example `1,44,509`. Add only the ones you need: this guards against fraud that sends texts to expensive foreign numbers. Guests with other numbers confirm their email address instead.

**Keep the credentials private.** Anyone who has them can send texts at your expense. If one leaks, delete it at the provider, make a new one and run `dcubby reconfigure`.

## Limits on codes

So that a public invitation link can't run up your bill, D-cubby limits the codes it sends:

| Limit | |
| --- | --- |
| A code works for | 10 minutes, 5 tries |
| Per email address or number | 5 an hour, 10 a day |
| Per internet address (guests at one place share one) | 100 an hour |
| Per Event | 500 a day |
| Whole server | 1,000 a day |

## If texts don't arrive

- If the test says the provider **refused** the message, the provider's error code and reason follow (phone numbers are left out). With Telnyx, a refused test usually means the sending number isn't assigned to a **Messaging Profile**, isn't enabled for messaging, or isn't in the same account as the API key.
- With Brevo, a refused test that mentions the key usually means the **SMTP key** was entered instead of the **API key**, or the key isn't allowed to send SMS. Check the account's SMS credits too.
- With Brevo, a code that arrives late or only during the day may have been sent as marketing: Brevo treats a text as marketing when it finds an opt-out code in it, and D-cubby's text ends with "Reply STOP to opt out." Brevo's log shows each message's type.
- Check that the registration or verification is **approved**, not only submitted.
- Check that the provider account has credit.
- Check that the guest hasn't replied STOP to your number.
- Look the message up in the provider's message log for the exact error. D-cubby's own log has the provider's error code and reason, never the number.
- Check that the guest's country code is in `SMS_COUNTRY_CODES`.

## Sources

Checked in December 2026; providers change their rules often.

- [Telnyx: send your first message](https://developers.telnyx.com/docs/messaging/messages/send-message)
- [Telnyx: sole proprietor 10DLC registration](https://support.telnyx.com/en/articles/13545282-guide-to-sole-proprietor-10dlc-brand-and-campaign-registration)
- [Telnyx: toll-free verification](https://developers.telnyx.com/docs/messaging/toll-free-verification)
- [Twilio: A2P 10DLC](https://www.twilio.com/docs/messaging/compliance/a2p-10dlc)
- [Brevo: send transactional SMS](https://developers.brevo.com/docs/transactional-sms-endpoints)
- [Brevo: register for a toll-free number](https://help.brevo.com/hc/en-us/articles/10201187096850)
- [Brevo: about API key permissions](https://help.brevo.com/hc/en-us/articles/40158277171474-About-API-key-permissions)
- [Twilio: toll-free verification](https://support.twilio.com/hc/en-us/articles/13264118705051-Toll-Free-Verification-Onboarding-Guide)
