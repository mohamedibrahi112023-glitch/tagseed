// نفس الملصقات اللي في frontend/src/stickers.js. لو غيّرت واحدة هناك، غيّرها هنا كمان.

class StickerDef {
  const StickerDef(this.id, this.name, this.svg);
  final String id;
  final String name;
  final String svg;
}

const stickers = <StickerDef>[
  StickerDef('glasses', 'نضارة شمس', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 72"><path d="M8 20 Q100 4 192 20" stroke="#111" stroke-width="6" fill="none" stroke-linecap="round"/><path d="M16 22h72q5 0 4 8l-6 22q-4 13-19 13H44q-15 0-20-14l-9-21q-2-8 3-8z" fill="#111"/><path d="M184 22h-72q-5 0-4 8l6 22q4 13 19 13h23q15 0 20-14l9-21q2-8-3-8z" fill="#111"/><path d="M30 31h20M126 31h20" stroke="#fff" stroke-opacity=".45" stroke-width="5" stroke-linecap="round"/></svg>'''),
  StickerDef('crown', 'تاج', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 140"><path d="M22 118 12 30l48 44 40-60 40 60 48-44-10 88z" fill="#F2C14E" stroke="#B8860B" stroke-width="6" stroke-linejoin="round"/><rect x="20" y="110" width="160" height="24" rx="6" fill="#E0A82E" stroke="#B8860B" stroke-width="6"/><circle cx="100" cy="72" r="12" fill="#C0392B"/><circle cx="56" cy="94" r="8" fill="#2E86C1"/><circle cx="144" cy="94" r="8" fill="#2E86C1"/></svg>'''),
  StickerDef('partyhat', 'طرطور', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 160"><path d="M60 12 110 150H10z" fill="#E74C3C"/><path d="M45 54 75 54M33 88 87 88M21 122 99 122" stroke="#F9E79F" stroke-width="10"/><circle cx="60" cy="13" r="12" fill="#F4D03F"/></svg>'''),
  StickerDef('mustache', 'شنب', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 70"><path d="M100 30C85 5 55 5 40 25 30 38 15 40 5 30c5 25 40 35 65 20 15-8 25-12 30-10 5-2 15 2 30 10 25 15 60 5 65-20-10 10-25 8-35-5C145 5 115 5 100 30z" fill="#3B2314"/></svg>'''),
  StickerDef('bowtie', 'بابيون', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 100"><path d="M100 50 20 10q-15 40 0 80z" fill="#8E44AD"/><path d="M100 50 180 10q15 40 0 80z" fill="#8E44AD"/><rect x="84" y="34" width="32" height="32" rx="8" fill="#6C3483"/></svg>'''),
  StickerDef('earrings', 'حلق', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 120"><circle cx="40" cy="12" r="7" fill="#D4AF37"/><path d="M40 19v18" stroke="#D4AF37" stroke-width="4"/><path d="M40 37 22 80h36z" fill="#2E86C1" stroke="#D4AF37" stroke-width="4" stroke-linejoin="round"/><circle cx="160" cy="12" r="7" fill="#D4AF37"/><path d="M160 19v18" stroke="#D4AF37" stroke-width="4"/><path d="M160 37l-18 43h36z" fill="#2E86C1" stroke="#D4AF37" stroke-width="4" stroke-linejoin="round"/></svg>'''),
  StickerDef('heart', 'قلب', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 90"><path d="M50 85C20 62 3 45 3 26 3 12 14 3 27 3c10 0 18 6 23 14 5-8 13-14 23-14 13 0 24 9 24 23 0 19-17 36-47 59z" fill="#E63946"/></svg>'''),
  StickerDef('star', 'نجمة', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 95"><path d="M50 3l12 33h35L69 57l11 35-30-21-30 21 11-35L3 36h35z" fill="#FFC300" stroke="#E0A800" stroke-width="3" stroke-linejoin="round"/></svg>'''),
  StickerDef('sparkle', 'لمعة', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><path d="M50 0c4 35 15 46 50 50-35 4-46 15-50 50-4-35-15-46-50-50 35-4 46-15 50-50z" fill="#FFD60A"/></svg>'''),
  StickerDef('bubble', 'فقاعة كلام', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 150"><path d="M20 10h160q15 0 15 15v70q0 15-15 15H80l-35 30 7-30H20Q5 110 5 95V25q0-15 15-15z" fill="#fff" stroke="#222" stroke-width="5" stroke-linejoin="round"/></svg>'''),
  StickerDef('arrow', 'سهم', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 80"><path d="M12 40h130" stroke="#E63946" stroke-width="14" stroke-linecap="round"/><path d="M128 10l60 30-60 30z" fill="#E63946" stroke="#E63946" stroke-width="4" stroke-linejoin="round"/></svg>'''),
  StickerDef('flower', 'وردة', r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><g fill="#F28AB2"><circle cx="50" cy="24" r="20"/><circle cx="76" cy="44" r="20"/><circle cx="66" cy="74" r="20"/><circle cx="34" cy="74" r="20"/><circle cx="24" cy="44" r="20"/></g><circle cx="50" cy="52" r="14" fill="#FFD166"/></svg>'''),
];

const emojis = <String>['😎', '🕶️', '👑', '🎩', '🧢', '🎀', '💍', '💄', '❤️', '⭐', '✨', '🔥', '🎉', '🌸', '🦋', '☀️', '🌙', '💬', '👍', '😂', '🥰', '😮', '🐱', '🍕'];
