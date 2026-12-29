# Naaksu server: Supabase ke saath chalana

Server do tarah chal sakta hai:

| | Database | Attachments |
|---|---|---|
| **Development** (kuch set na karein) | SQLite file (`-db`) | folder (`-blobs`) |
| **Production** | Supabase Postgres (`DATABASE_URL`) | Supabase Storage (`SUPABASE_URL` + `SUPABASE_SERVICE_KEY`) |

Chats aur message history kabhi server par nahi jati (end-to-end encryption). Supabase mein sirf accounts, public keys, offline phones ke liye encrypted messages ki qatar, aur encrypted files ka record hota hai.

## 1. Supabase project

1. supabase.com par naya project banayein. Region apne users ke qareeb chunein (Pakistan ke liye Mumbai ya Singapore).
2. **SQL Editor** kholein, `supabase/migrations/20261214000000_naaksu_server.sql` poori paste karein aur **Run** dabayein. Phir `supabase/migrations/` ki baqi saari files bhi isi tarah, naam (tareekh) ki tarteeb se. Koi reh jaye to server shuru nahi hota aur bata deta hai.
3. Server ke role ka password set karein (SQL Editor mein, lamba random password):
   ```sql
   alter role naaksu_server with password 'yahan-lamba-random-password';
   ```
4. **Storage** → **New bucket** → naam `naaksu-blobs`, **Public bucket OFF** (private).
5. Optional: **Database → Extensions** mein `pg_cron` on karein aur migration ki aakhri line chalayein. Is ke baghair bhi server har ghante safai khud karta hai.

## 2. Connection string

**Project Settings → Database → Connection string**. "Session pooler" (port 5432) ya "Direct connection" lein. User ki jagah `naaksu_server` likhein:

- Session pooler: `postgresql://naaksu_server.<project-ref>:<password>@aws-0-<region>.pooler.supabase.com:5432/postgres?sslmode=require`
- Direct: `postgresql://naaksu_server:<password>@db.<project-ref>.supabase.co:5432/postgres?sslmode=require`

"Transaction pooler" (port 6543) istemal karna ho to aakhir mein `&default_query_exec_mode=simple_protocol` lagayein.

## 3. Secrets (environment variables, kabhi code ya git mein nahi)

| Variable | Kahan se |
|---|---|
| `DATABASE_URL` | upar wali connection string |
| `SUPABASE_URL` | Project Settings → API → Project URL |
| `SUPABASE_SERVICE_KEY` | Project Settings → API → `service_role` key (sirf server par; app ya web mein kabhi nahi) |
| `GEMINI_API_KEY` | Google AI Studio (Smart mode) |
| `SMTP_PASS` | email provider (sign-in codes) |
| `GEMINI_PAID_API_KEY` | (ikhtiyari) billing wale Google project ki key, paid Gemini model ke liye. Na ho to `GEMINI_API_KEY` hi istemal hoti hai |
| `XAI_API_KEY` | (ikhtiyari) xAI console, Grok ke liye |
| `DASHSCOPE_API_KEY` | (ikhtiyari) Alibaba Cloud Model Studio (international), Qwen ke liye |
| `ADMIN_PASSWORD` | khud banayein, kam az kam 10 harf (lamba aur random behtar). Is se `/admin` par admin dashboard khulta hai: users, reports, support chats, ban/delete, server settings. Na ho to dashboard band rehta hai. |

## 4. Aasaan tareeqa: `deploy/` folder (Oracle Cloud / koi bhi Ubuntu VPS)

1. Apne computer par Linux binary banayein:
   ```powershell
   powershell -ExecutionPolicy Bypass -File deploy\build.ps1
   ```
2. Poora `deploy/` folder server par bhejein:
   ```powershell
   scp -i <ssh-key> -r deploy ubuntu@<server-ip>:~/
   ```
   Pehle Firebase ki key `deploy/fcm.json` naam se is folder mein copy kar lein (push notifications ke liye; git isay ignore karta hai).
3. Server par (SSH se) chalayein:
   ```sh
   sudo bash ~/deploy/install.sh naaksu.duckdns.org
   ```
   Pehli baar ye `/etc/naaksu/naaksu.env` banata hai aur ruk jata hai. Usay `sudo nano /etc/naaksu/naaksu.env` se bharein (Supabase, Brevo, Gemini), phir wahi command dobara chalayein.
4. Optional: DuckDNS ka token `/etc/naaksu/duckdns.token` mein rakh dein (`sudo sh -c 'echo TOKEN > /etc/naaksu/duckdns.token && chmod 600 /etc/naaksu/duckdns.token'`), script har 5 minute IP update karegi.
5. Oracle console mein ports kholein (script aakhir mein bata deti hai): TCP 80, 443, 3478 aur UDP 3478, 49160-49200.

Script ye sab lagati hai: Naaksu server (systemd, crash par khud restart), Caddy (HTTPS khud), coturn (calls ke liye TURN), aur firewall.

## 5. Haath se chalana

```sh
./naaksu-server -addr 127.0.0.1:8080 -dev=false \
  -smtp-host smtp.example.com -smtp-user you@example.com -smtp-from no-reply@aapkadomain.com
```

Start par log mein yeh dikhna chahiye:

```
database: postgres postgresql://***@...
attachments: Supabase Storage bucket "naaksu-blobs"
agent: Gemini (gemini-3.5-flash-lite)
```

`-dev=false` zaroori hai, warna sign-in code API ke jawab mein wapas aata hai.

Server ke aage Caddy lagayein (`https` khud):

```
api.aapkadomain.com {
    reverse_proxy 127.0.0.1:8080
}
```

## Ek hi server process

Real-time connections (WebSocket) server ki memory mein hain. Abhi ek hi process chalayein; do copies ek doosre ke users tak messages live nahi pahuncha sakti.

## App ke andar update (in-app update)

Naya version release karne ka tareeqa:

1. `app/pubspec.yaml` mein `version: 1.0.1+2` jaisa naya number likhein. Aakhri hissa (`+2`) har release par barhayein: app isi se pehchanti hai ke update naya hai.
2. Installers banayein, saath "kya naya hai" bhi:
   `powershell -ExecutionPolicy Bypass -File app\tool\build_installers.ps1 -NotesUr "Naye stickers" -NotesEn "New stickers"`
   Purane version ko band karna ho to `-MinBuild 2` bhi dein (us se purani app update ke baghair nahi chalegi).
3. `dist\` se `latest.json`, `Naaksu-x.y.z.apk` aur `Naaksu-Setup-x.y.z.exe` server ke `updates/` folder mein copy karein (server ke chalne wale folder mein, ya `-updates /path`).

Phir app khud batati hai: Android (seedhi APK) aur Windows par download, SHA-256 ki jaanch aur install; Google Play wali app Play ka apna update kholti hai; web page dobara load hota hai.

### GitHub release (server ke baghair bhi)
App GitHub ki aakhri release bhi dekhti hai (`hamxa8769/naaksu`). Installers banne ke baad:
`gh release create v1.0.2 --title "Naaksu 1.0.2" dist\Naaksu-Setup-1.0.2.exe dist\Naaksu-1.0.2.apk dist\latest.json`
Teeno files zaroori hain; `latest.json` ke baghair app ko update nazar nahi aata.


## AI agent: muft had, credits aur paid models

Admin dashboard → **AI & credits**:

1. Provider ki key server par lagayein (upar wali table), phir server restart karein.
2. Model ka asal naam aur us ki qeemat (input/output, $ per 1M tokens) provider ke apne pricing page se dekh kar likhein, apna markup (%) likhein, aur "On for users" karein. Qeemat ke baghair model on nahi hota.
3. Rozana ke muft sawal bhi yahin se.
4. Credits kisi user ko: Users → user kholein → "Add credits". 1 credit = $0.001.

Users ko credits **bechne** ke liye abhi koi payment juri hui nahi. Android app mein digital cheez bechne ke liye Google Play Billing lazmi hai.
Provider apni qeemat badle to yahan bhi badlein, warna farq aap ki jeb se jayega.
