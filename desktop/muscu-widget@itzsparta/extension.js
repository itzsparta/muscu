// Barre du haut GNOME : séances de la semaine et dernières séances (GET /api/v1/recent du Worker health-mcp).
import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Soup from 'gi://Soup?version=3.0';
import St from 'gi://St';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';

Gio._promisify(Soup.Session.prototype, 'send_and_read_async', 'send_and_read_finish');

const CONFIG = GLib.build_filenamev([GLib.get_user_config_dir(), 'muscu-widget', 'config.json']);
const REFRESH_S = 30 * 60;
const SHOWN = 5;

const midnight = (dt) => GLib.DateTime.new_local(dt.get_year(), dt.get_month(), dt.get_day_of_month(), 0, 0, 0);
const localDay = (ts) => midnight(GLib.DateTime.new_from_unix_local(ts));

function duration(s) {
    const min = Math.round(s / 60);
    return min < 60 ? `${min} min` : `${Math.floor(min / 60)} h ${String(min % 60).padStart(2, '0')}`;
}

const volume = (kg) => (kg >= 1000 ? `${(kg / 1000).toFixed(1).replace('.', ',')} t` : `${Math.round(kg)} kg`);

function ago(ts, today) {
    const d = Math.round((today.to_unix() - localDay(ts).to_unix()) / 86400);
    return d <= 0 ? 'auj.' : d === 1 ? 'hier' : `${d} j`;
}

export default class MuscuWidget extends Extension {
    enable() {
        this._session = new Soup.Session({timeout: 20});
        this._button = new PanelMenu.Button(0.0, 'Muscu');
        this._label = new St.Label({text: '💪 …', y_align: Clutter.ActorAlign.CENTER});
        this._button.add_child(this._label);
        Main.panel.addToStatusArea(this.uuid, this._button);
        this._refresh();
        this._timer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, REFRESH_S, () => {
            this._refresh();
            return GLib.SOURCE_CONTINUE;
        });
    }

    disable() {
        GLib.source_remove(this._timer);
        this._timer = 0;
        this._session.abort();
        this._session = null;
        this._button.destroy();
        this._button = null;
        this._label = null;
    }

    async _refresh() {
        let cfg;
        try {
            cfg = JSON.parse(new TextDecoder().decode(GLib.file_get_contents(CONFIG)[1]));
        } catch {
            this._render(null, `Config absente ou invalide : ${CONFIG}`);
            return;
        }
        const msg = Soup.Message.new('GET', `${String(cfg.url).replace(/\/+$/, '')}/api/v1/recent`);
        if (!msg) {
            this._render(null, `URL invalide dans ${CONFIG}`);
            return;
        }
        msg.request_headers.append('Authorization', `Bearer ${cfg.token}`);
        try {
            const bytes = await this._session.send_and_read_async(msg, GLib.PRIORITY_DEFAULT, null);
            if (msg.get_status() !== Soup.Status.OK) throw new Error(`HTTP ${msg.get_status()}`);
            this._render(JSON.parse(new TextDecoder().decode(bytes.get_data())).workouts, null);
        } catch (e) {
            if (this._button) this._render(null, `Erreur : ${e.message}`);
        }
    }

    _render(workouts, error) {
        if (!this._button) return; // désactivée pendant la requête
        const menu = this._button.menu;
        menu.removeAll();
        const info = (text) => menu.addMenuItem(new PopupMenu.PopupMenuItem(text, {reactive: false}));
        if (error) {
            this._label.text = '💪 ?';
            info(error);
        } else {
            const now = GLib.DateTime.new_now_local();
            const today = midnight(now);
            const monday = today.add_days(1 - now.get_day_of_week()).to_unix();
            const week = workouts.filter((w) => w.start_ts >= monday).length;
            this._label.text = workouts.length ? `💪 ${week} · ${ago(workouts[0].start_ts, today)}` : '💪 0';
            info(`Cette semaine : ${week} séance${week > 1 ? 's' : ''}`);
            menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
            for (const w of workouts.slice(0, SHOWN)) {
                const day = GLib.DateTime.new_from_unix_local(w.start_ts).format('%a %d/%m');
                info(`${day}   ${w.name || 'Séance'}   ${duration(w.end_ts - w.start_ts)} · ${w.sets} séries · ${volume(w.volume_kg)}`);
            }
        }
        menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
        menu.addAction('Rafraîchir', () => this._refresh());
    }
}
