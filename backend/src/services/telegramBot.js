'use strict';

const TelegramBot = require('node-telegram-bot-api');

function startTelegramBot({ botToken, adminId, licenseService, subdomainService }) {
  if (!botToken || !adminId) {
    console.log('[Telegram] BOT_TOKEN / ADMIN_ID belum diatur. Mode API tanpa Bot aktif.');
    return null;
  }

  const bot = new TelegramBot(botToken, { polling: true });
  const botState = {};
  const adminStr = String(adminId);

  const sendMainMenu = (chatId) => {
    const options = {
      reply_markup: JSON.stringify({
        inline_keyboard: [
          [
            { text: '➕ Buat Lisensi', callback_data: 'create' },
            { text: '💰 Top-up Poin', callback_data: 'topup' },
          ],
          [
            { text: '📋 Daftar Lisensi', callback_data: 'list' },
            { text: '📊 Statistik', callback_data: 'stats' },
          ],
          [
            { text: '🧹 Clear Cache', callback_data: 'clear_cache' },
            { text: '🗑️ Hapus Lisensi', callback_data: 'delete' },
          ],
        ],
      }),
    };
    bot.sendMessage(
      chatId,
      '🛠️ *Panel Admin Scanbug Pro v3.0*\n\nSilakan pilih menu kontrol di bawah ini:',
      { parse_mode: 'Markdown', ...options }
    );
  };

  bot.onText(/\/start/, (msg) => {
    if (String(msg.chat.id) !== adminStr) return;
    botState[msg.chat.id] = null;
    sendMainMenu(msg.chat.id);
  });

  bot.on('callback_query', (query) => {
    const chatId = query.message.chat.id;
    if (String(chatId) !== adminStr) return;

    const action = query.data;
    if (action === 'create') {
      botState[chatId] = { step: 'AWAITING_POINTS' };
      bot.sendMessage(
        chatId,
        'Berapa jumlah poin untuk lisensi baru?\n\n*(Ketik angkanya saja, misal: 50)*',
        { parse_mode: 'Markdown' }
      );
    } else if (action === 'topup') {
      botState[chatId] = { step: 'AWAITING_TOPUP' };
      bot.sendMessage(
        chatId,
        'Masukkan format `KODE POIN` untuk menambah poin.\nContoh: `VIP-A1B2C3 50`',
        { parse_mode: 'Markdown' }
      );
    } else if (action === 'list') {
      const db = licenseService.readDb();
      const entries = Object.entries(db);
      let text = '📋 *Daftar Lisensi & Sisa Poin:*\n\n';
      if (entries.length === 0) {
        text += '_Belum ada lisensi terdaftar._\n';
      } else {
        for (const [key, pts] of entries) {
          text += `🔑 \`${key}\` : *${pts} Poin*\n`;
        }
      }
      bot.sendMessage(chatId, text, { parse_mode: 'Markdown' });
      sendMainMenu(chatId);
    } else if (action === 'stats') {
      const lStats = licenseService.getStats();
      const cStats = subdomainService.getCacheStats();
      const uptimeMin = Math.floor(process.uptime() / 60);
      const text =
        `📊 *Statistik Server Scanbug v3.0*\n\n` +
        `• Total Lisensi VIP: *${lStats.totalLicenses}*\n` +
        `• Total Sisa Poin: *${lStats.totalPoints}*\n` +
        `• IP Gratis Hari Ini: *${lStats.activeFreeIpsToday}*\n` +
        `• Domain di Cache: *${cStats.cachedDomains}*\n` +
        `• Uptime: *${uptimeMin} menit*`;
      bot.sendMessage(chatId, text, { parse_mode: 'Markdown' });
      sendMainMenu(chatId);
    } else if (action === 'clear_cache') {
      subdomainService.clearCache();
      bot.sendMessage(chatId, '🧹 Cache subdomain berhasil dibersihkan!', {
        parse_mode: 'Markdown',
      });
      sendMainMenu(chatId);
    } else if (action === 'delete') {
      botState[chatId] = { step: 'AWAITING_DELETE' };
      bot.sendMessage(chatId, 'Ketik atau *paste kode lisensi* yang ingin dihapus:', {
        parse_mode: 'Markdown',
      });
    }

    bot.answerCallbackQuery(query.id).catch(() => {});
  });

  bot.on('message', (msg) => {
    const chatId = msg.chat.id;
    if (String(chatId) !== adminStr || !msg.text || msg.text.startsWith('/')) return;

    const state = botState[chatId];
    if (!state) return;

    const text = msg.text.trim();

    if (state.step === 'AWAITING_POINTS') {
      const points = parseInt(text, 10);
      if (!Number.isInteger(points) || points <= 0) {
        bot.sendMessage(chatId, '⚠️ *Gagal!* Harap masukkan angka bulat positif.', {
          parse_mode: 'Markdown',
        });
      } else {
        const created = licenseService.createLicense(points);
        bot.sendMessage(
          chatId,
          `✅ *Lisensi Berhasil Dibuat!*\n\n🔑 Kode: \`${created.code}\`\n💰 Poin: *${created.points}*`,
          { parse_mode: 'Markdown' }
        );
      }
      botState[chatId] = null;
      setTimeout(() => sendMainMenu(chatId), 800);
    } else if (state.step === 'AWAITING_TOPUP') {
      const [code, ptsStr] = text.split(/\s+/);
      const delta = parseInt(ptsStr, 10);
      if (!code || !Number.isInteger(delta) || delta <= 0) {
        bot.sendMessage(chatId, '⚠️ Format salah. Gunakan: `KODE POIN` (misal `VIP-123456 50`)', {
          parse_mode: 'Markdown',
        });
      } else {
        const updated = licenseService.addPoints(code, delta);
        if (!updated) {
          bot.sendMessage(chatId, `⚠️ Lisensi \`${code}\` tidak ditemukan.`, {
            parse_mode: 'Markdown',
          });
        } else {
          bot.sendMessage(
            chatId,
            `✅ *Top-up Berhasil!*\n🔑 Kode: \`${updated.code}\`\n💰 Total Poin: *${updated.points}*`,
            { parse_mode: 'Markdown' }
          );
        }
      }
      botState[chatId] = null;
      setTimeout(() => sendMainMenu(chatId), 800);
    } else if (state.step === 'AWAITING_DELETE') {
      const removed = licenseService.deleteLicense(text);
      if (removed) {
        bot.sendMessage(chatId, `🗑️ Lisensi \`${text}\` berhasil dihapus.`, {
          parse_mode: 'Markdown',
        });
      } else {
        bot.sendMessage(chatId, `⚠️ Lisensi \`${text}\` tidak ditemukan!`, {
          parse_mode: 'Markdown',
        });
      }
      botState[chatId] = null;
      setTimeout(() => sendMainMenu(chatId), 800);
    }
  });

  console.log('[Telegram] Bot Admin Panel aktif.');
  return bot;
}

module.exports = { startTelegramBot };
