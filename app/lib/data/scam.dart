/// Looks for the usual signs of a scam in a message from someone new. It runs
/// only on this phone: nothing is sent anywhere, and it can be wrong.
enum ScamSign { money, code, prize, job, link, hurry }

const _signs = {
  ScamSign.code: r'\b(otp|o\.t\.p|verification code|6[- ]?digit|code (bhej|send|share|bata)\w*|(send|share|forward|bhej\w*) (me )?(the |your )?(code|otp|pin)|pin (code )?(bata|bhej)\w*|cvv)\b',
  ScamSign.prize: r'\b(lottery|jackpot|you (have )?won|winner|inaam|prize|lucky draw|jeeto pakistan|bisp|ehsaas program|gift card|claim (your|now))\b',
  ScamSign.job: r'\b(part[- ]?time job|work from home|earn (up to )?(rs|pkr|\$|usd)?\s?\d+|ghar baith\w* (kama|paisa|paise)\w*|daily (income|profit)|online kamai|guaranteed (profit|return)|double your|crypto invest\w*|investment plan)\b',
  ScamSign.money: r'\b(easypaisa|jazz ?cash|western union|bank account|account number|iban|send (me )?money|transfer (money|the amount)|paisa?e? bhej\w*|advance (fee|payment)|registration fee|processing fee|load bhej\w*)\b',
  ScamSign.hurry: r'\b(urgent(ly)?|immediately|act now|last chance|within 24 hours|account (will be )?(blocked|suspended|band)|police case|legal action|fia|arrest)\b',
  ScamSign.link: r'(bit\.ly|tinyurl\.com|t\.co|cutt\.ly|is\.gd|rebrand\.ly|https?://\d{1,3}(\.\d{1,3}){3}|https?://[^\s/]*(xn--|\.top\b|\.xyz\b|\.click\b|\.icu\b|\.vip\b|\.buzz\b))',
};

final _res = {for (final e in _signs.entries) e.key: RegExp(e.value, caseSensitive: false)};

/// The signs in [texts] together. One alone is common in honest messages, so
/// [looksLikeScam] wants two, or someone asking for a code.
Set<ScamSign> scamSigns(Iterable<String> texts) => {
      for (final t in texts)
        for (final e in _res.entries)
          if (e.value.hasMatch(t)) e.key,
    };

bool looksLikeScam(Set<ScamSign> signs) => signs.length >= 2 || signs.contains(ScamSign.code);
