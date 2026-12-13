package fr.shopatat.perfectype;

import java.util.HashMap;
import java.util.Map;

/**
 * L'appli où l'on dicte, donnée à Claude en Auto pour choisir la forme (Gmail → Email, WhatsApp → Message…).
 * Sur Android, le clavier connaît directement l'appli (EditorInfo.packageName), sans l'astuce de l'iPhone.
 * Les plus courantes ont leur nom ; une autre passe par son identifiant (Claude reconnaît la plupart).
 */
final class AppliHote {
    private AppliHote() {}

    private static final Map<String, String> NOMS = new HashMap<>();
    static {
        String[][] l = {
            {"com.google.android.gm", "Gmail"}, {"com.microsoft.office.outlook", "Outlook"}, {"com.readdle.spark", "Spark"},
            {"ch.protonmail.android", "Proton Mail"}, {"com.yahoo.mobile.client.android.mail", "Yahoo Mail"},
            {"com.samsung.android.email.provider", "Samsung Email"}, {"com.fsck.k9", "K-9 Mail"}, {"net.thunderbird.android", "Thunderbird"},
            {"com.google.android.apps.messaging", "Messages"}, {"com.samsung.android.messaging", "Messages"},
            {"com.whatsapp", "WhatsApp"}, {"com.whatsapp.w4b", "WhatsApp Business"}, {"org.telegram.messenger", "Telegram"},
            {"org.thoughtcrime.securesms", "Signal"}, {"com.facebook.orca", "Messenger"}, {"com.instagram.android", "Instagram"},
            {"com.discord", "Discord"}, {"com.twitter.android", "X"}, {"com.Slack", "Slack"}, {"com.microsoft.teams", "Teams"},
            {"com.linkedin.android", "LinkedIn"}, {"com.snapchat.android", "Snapchat"}, {"com.facebook.katana", "Facebook"},
            {"com.google.android.keep", "Keep"}, {"com.samsung.android.app.notes", "Samsung Notes"}, {"notion.id", "Notion"},
            {"md.obsidian", "Obsidian"}, {"com.microsoft.office.word", "Word"}, {"com.google.android.apps.docs.editors.docs", "Google Docs"},
            {"com.microsoft.office.onenote", "OneNote"},
            {"com.anthropic.claude", "Claude"}, {"com.openai.chatgpt", "ChatGPT"}, {"com.google.android.apps.bard", "Gemini"},
            {"com.microsoft.copilot", "Copilot"}, {"ai.x.grok", "Grok"}, {"ai.perplexity.app.android", "Perplexity"},
            {"com.android.chrome", "Chrome"}, {"org.mozilla.firefox", "Firefox"}, {"com.brave.browser", "Brave"},
            {"com.google.android.googlequicksearchbox", "Google"},
        };
        for (String[] e : l) NOMS.put(e[0], e[1]);
    }

    static String nom(String id) {
        if (id == null) return null;
        id = id.trim();
        if (id.isEmpty() || id.startsWith("fr.shopatat.perfectype")) return null;
        String n = NOMS.get(id);
        return n != null ? n : id;
    }
}
