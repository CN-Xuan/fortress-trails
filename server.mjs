import http from 'node:http';
import { readFile, writeFile, rename } from 'node:fs/promises';
import { join, resolve } from 'node:path';

const gamePath = process.argv[2] ? resolve(process.argv[2]) : null;
const folder = gamePath && join(gamePath, 'dfhack-config');
const port = Number(process.argv[3] || process.env.ADVENTURE_3D_PORT || 8765);
const origin = `http://127.0.0.1:${port}`;
const directions = new Set(['N', 'S', 'W', 'E', 'NE', 'NW', 'SE', 'SW', 'UP', 'DOWN']);
let submitting = false;
let lastSnapshot;

function hasPart(entity, id) {
    return id === undefined || Object.values(entity[7]?.parts || {}).some(part => part.id === Number(id));
}

async function state() {
    if (!folder) return { demo: true };
    let bridgeStatus = 'waiting_script';
    for (let attempt = 0; attempt < 3; attempt++) {
        try {
            const snapshot = JSON.parse(await readFile(join(folder, 'adventure-3d-state.json'), 'utf8'));
            if (Math.abs(Date.now() / 1000 - snapshot.time) < 3 && snapshot.session) {
                lastSnapshot = snapshot;
                return snapshot;
            }
            if (snapshot.session) bridgeStatus = 'stale';
            break;
        } catch (error) {
            if (error.code === 'ENOENT') break;
            if (!(error instanceof SyntaxError) && error.code !== 'EBUSY') throw error;
            // DFHack can be writing the same snapshot while this request reads it.
            await new Promise(resolve => setTimeout(resolve, 12));
            if (attempt === 2 && lastSnapshot && Math.abs(Date.now() / 1000-lastSnapshot.time)<3) {
                return {...lastSnapshot, stale:true};
            }
        }
    }
    return { ready: false, bridge_status: bridgeStatus };
}

http.createServer(async (req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    try {
        if (req.headers.host !== `127.0.0.1:${port}`) return res.writeHead(403).end();
        if (req.method === 'GET' && req.url === '/bridge') {
            res.setHeader('Content-Type', 'application/json');
            return res.end(JSON.stringify({ protocol: 'adventure-local-1', game_path: gamePath }));
        }
        if (req.method === 'GET' && req.url === '/') {
            res.setHeader('Content-Type', 'text/html; charset=utf-8');
            return res.end(await readFile(new URL('./view.html', import.meta.url)));
        }
        if (req.method === 'GET' && req.url === '/state') {
            res.setHeader('Content-Type', 'application/json');
            return res.end(JSON.stringify(await state()));
        }
        const direction = req.url?.slice('/move/'.length);
        const interaction = req.url?.match(/^\/interact\/(item|unit|fixture|display)\/(\d{1,10})$/);
        const itemContext = req.url?.match(/^\/context\/item\/(\d{1,10})$/);
        const tileContext = req.url?.match(/^\/context\/tile\/(\d{1,6})\/(\d{1,6})\/(\d{1,6})$/);
        const objectDetail = req.url?.match(/^\/detail\/(item|fixture|display)\/(\d{1,10})$/);
        const combat = req.url?.match(/^\/combat\/(\d{1,10})(?:\/(\d{1,5}))?$/);
        const menu = req.url?.match(/^\/menu\/(\d{1,10})\/(\d{1,4}|-[12])$/);
        const barter = req.url?.match(/^\/barter\/(\d{1,10})\/(\d{1,4})\/(\d{1,10})$/);
        const storage = req.url?.match(/^\/storage\/(\d{1,10})\/(\d{1,10})\/(store|take)$/);
        const rest = req.url?.match(/^\/rest\/(\d{1,10})\/(sleep|wait)\/(dawn|[1-9]|1[0-2])$/);
        const movement = req.url?.startsWith('/move/') && directions.has(direction);
        const inventory = req.url === '/inventory';
        const survival = req.url === '/survival';
        const actionMenu = req.url?.match(/^\/action\/(movement|craft|ability|perform|companions|rest|reports|hold|sneak|search|wait|draw|jump|toss|item|stance|game_menu)$/);
        const worldTarget = req.url?.match(/^\/target\/(\d{1,10})\/(jump|throw|ability)\/(\d{1,6})\/(\d{1,6})\/(\d{1,6})(?:\/(\d{1,10}))?$/);
        const journal = req.url === '/journal';
        const journalPage = req.url?.match(/^\/journal\/page\/(agreements|events|sites|people|factions|regions|bestiary|artifacts|intrigue)$/);
        const travelMap = req.url === '/travel/map';
        const travelStart = req.url === '/travel/start';
        const travelEnd = req.url === '/travel/end';
        const travelMove = req.url?.match(/^\/travel\/move\/(N|NE|E|SE|S|SW|W|NW)$/);
        const transfer = req.url?.match(/^\/inventory\/(\d{1,10})\/(\d{1,10})\/(equip|pack)$/);
        const reload = req.url === '/ranged/reload';
        const cancelReload = req.url === '/ranged/cancel';
        const shot = req.url?.match(/^\/ranged\/fire\/(\d{1,6})\/(\d{1,6})\/(\d{1,6})(?:\/(\d{1,10})(?:\/(\d{1,5}))?)?$/);
        const inspect = req.url?.match(/^\/ranged\/inspect\/(\d{1,6})\/(\d{1,6})\/(\d{1,6})\/(\d{1,10})$/);
        if (req.method === 'POST' && (movement || interaction || itemContext || tileContext || objectDetail || menu || barter || storage || rest || inventory || survival || actionMenu || worldTarget || journal || journalPage || transfer || combat ||
            travelMap || travelStart || travelEnd || travelMove || reload || cancelReload || shot || inspect)) {
            if (req.headers.origin !== origin) return res.writeHead(403).end();
            if (!folder || submitting) return res.writeHead(409).end();
            submitting = true;
            try {
                const snapshot = await state();
                if (snapshot.stale || snapshot.inventory_busy || snapshot.world_action_busy) return res.writeHead(409).end();
                if (transfer) {
                    if (snapshot.menu?.layout !== 'inventory_grid' || snapshot.menu.revision !== Number(transfer[1])) {
                        return res.writeHead(409).end();
                    }
                    if (!(Array.isArray(snapshot.menu.rows) && snapshot.menu.rows.some(
                        row=>row.item?.id === Number(transfer[2]) && row.side !== transfer[3]))) {
                        return res.writeHead(404).end();
                    }
                } else if (barter) {
                    const row = snapshot.menu?.rows?.[Number(barter[2])-1];
                    if (snapshot.menu?.kind!=='barter' || snapshot.menu.revision!==Number(barter[1]) ||
                        !row || row.instruction || !['item','currency'].includes(row.action) || Number(barter[3])>row.max) {
                        return res.writeHead(409).end();
                    }
                } else if (storage) {
                    const side=storage[3]==='store' ? 'pack' : 'container';
                    if (snapshot.menu?.kind!=='storage' || snapshot.menu.revision!==Number(storage[1]) ||
                        !snapshot.menu.rows?.some(row=>row.side===side && row.item?.id===Number(storage[2]) && !row.instruction)) {
                        return res.writeHead(409).end();
                    }
                } else if (rest) {
                    if (!['object_rest','field_rest'].includes(snapshot.menu?.kind) || snapshot.menu.revision!==Number(rest[1]) || !snapshot.menu.rest) {
                        return res.writeHead(409).end();
                    }
                } else if (worldTarget) {
                    const [, revision, mode, x, y, z, id] = worldTarget;
                    if (snapshot.menu?.kind !== 'world_target' || snapshot.menu.revision !== Number(revision) ||
                        snapshot.menu.target_mode !== mode) return res.writeHead(409).end();
                    if (!snapshot.tiles?.some(tile => tile[0] === Number(x) && tile[1] === Number(y) && tile[2] === Number(z))) {
                        return res.writeHead(404).end();
                    }
                    if (id && !snapshot.entities?.some(entity => entity[0] === 'unit' && entity[1] === Number(id) &&
                        entity[2] === Number(x) && entity[3] === Number(y) && entity[4] === Number(z))) return res.writeHead(404).end();
                } else if (journalPage) {
                    if (snapshot.menu?.kind!=='journal') return res.writeHead(409).end();
                } else if (travelMap) {
                    if (!snapshot.ready && snapshot.menu?.kind!=='journal') return res.writeHead(409).end();
                } else if (travelStart) {
                    if (snapshot.menu?.kind!=='travel_plan') return res.writeHead(409).end();
                } else if (travelMove || travelEnd) {
                    if (snapshot.menu?.kind!=='travel') return res.writeHead(409).end();
                } else if (journal && snapshot.menu?.kind==='travel_plan') {
                    // The planner can open the native journal without departing.
                } else if (menu) {
                    const index = Number(menu[2]);
                    if (snapshot.menu?.kind==='travel' || snapshot.menu?.revision !== Number(menu[1]) ||
                        (index === -1 && !snapshot.menu.can_scroll_up) ||
                        (index === -2 && (!snapshot.menu.scrolling || snapshot.menu.can_scroll_down === false)) ||
                        (index > 0 && (!snapshot.menu.rows?.[index-1] ||
                            snapshot.menu.rows[index-1].instruction))) return res.writeHead(409).end();
                } else if (!snapshot.ready && !(cancelReload && snapshot.session)) return res.writeHead(409).end();
                if (interaction && !(Array.isArray(snapshot.entities) && snapshot.entities.some(
                    entity => entity[0] === interaction[1] && entity[1] === Number(interaction[2])))) {
                    return res.writeHead(404).end();
                }
                if (itemContext && !snapshot.entities?.some(entity=>entity[0]==='item' && entity[1]===Number(itemContext[1]))) {
                    return res.writeHead(404).end();
                }
                if (tileContext) {
                    const [x, y, z] = tileContext.slice(1).map(Number);
                    if (snapshot.pos?.[2] !== z || !snapshot.tiles?.some(tile =>
                        tile[0] === x && tile[1] === y && tile[2] === z)) return res.writeHead(404).end();
                }
                if (objectDetail && !snapshot.entities?.some(entity =>
                    entity[0] === objectDetail[1] && entity[1] === Number(objectDetail[2]) && entity[4] === snapshot.pos?.[2])) {
                    return res.writeHead(404).end();
                }
                if (combat && !(Array.isArray(snapshot.entities) && snapshot.entities.some(
                    entity => entity[0] === 'unit' && entity[1] === Number(combat[1]) && hasPart(entity,combat[2])))) {
                    return res.writeHead(404).end();
                }
                const ranged = shot || inspect;
                if (ranged) {
                    if (!snapshot.ranged?.loaded) return res.writeHead(409).end();
                    if (ranged[4] && !(Array.isArray(snapshot.entities) && snapshot.entities.some(
                        entity => entity[0]==='unit' && entity[1]===Number(ranged[4]) &&
                            entity[2]===Number(ranged[1]) && entity[3]===Number(ranged[2]) && entity[4]===Number(ranged[3])
                            && hasPart(entity,ranged[5])))) {
                        return res.writeHead(404).end();
                    }
                }
                const target = join(folder, 'adventure-3d-move.txt');
                let pending = '';
                try { pending = await readFile(target, 'utf8'); } catch (error) {
                    if (error.code !== 'ENOENT') throw error;
                }
                const [token, seq, time] = pending.split(' ');
                const now = Math.floor(Date.now() / 1000);
                if (token === snapshot.session && +seq > snapshot.ack && now - +time <= 1) {
                    return res.writeHead(409).end();
                }
                const sequence = Math.max(snapshot.ack, token === snapshot.session ? +seq || 0 : 0) + 1;
                const action = ranged ? (shot ? 'SHOOT ' : 'INSPECT ')+ranged.slice(1).filter(value=>value!==undefined).join(' ')
                    : reload ? 'RELOAD' : cancelReload ? 'CANCELRELOAD'
                    : combat ? 'ATTACK '+combat.slice(1).filter(value=>value!==undefined).join(' ')
                    : transfer ? `${transfer[3].toUpperCase()} ${transfer[1]} ${transfer[2]}`
                    : barter ? `BARTER ${barter[1]} ${barter[2]} ${barter[3]}`
                    : storage ? `${storage[3].toUpperCase()} ${storage[1]} ${storage[2]}`
                    : rest ? `REST ${rest[1]} ${rest[2]} ${rest[3]}`
                    : travelMap ? 'TRAVELMAP' : travelStart ? 'TRAVELSTART' : travelEnd ? 'TRAVELEND'
                    : travelMove ? `TRAVELMOVE ${travelMove[1]}`
                    : worldTarget ? 'POINT '+worldTarget.slice(1).filter(value=>value!==undefined).join(' ')
                    : actionMenu ? `ACTION ${actionMenu[1]}`
                    : inventory ? 'INVENTORY' : survival ? 'SURVIVAL' : journal ? 'JOURNAL'
                    : journalPage ? `JOURNALPAGE ${journalPage[1]}` : menu ? `MENU ${menu[1]} ${menu[2]}`
                    : tileContext ? 'TILECONTEXT '+tileContext.slice(1).join(' ')
                    : objectDetail ? `OBJECTDETAIL ${{item:'OBJECT',fixture:'FIXTURE',display:'DISPLAY'}[objectDetail[1]]} ${objectDetail[2]}`
                    : itemContext ? `OBJECT ${itemContext[1]}` : interaction
                    ? `${{item:'PICKUP',unit:'TALK',fixture:'FIXTURE',display:'DISPLAY'}[interaction[1]]} ${interaction[2]}` : direction;
                await writeFile(target + '.tmp', `${snapshot.session} ${sequence} ${now} ${action}`);
                await rename(target + '.tmp', target);
                return res.writeHead(204).end();
            } finally { submitting = false; }
        }
        res.writeHead(404).end();
    } catch (error) {
        console.error(error.message);
        res.writeHead(500).end();
    }
}).listen(port, '127.0.0.1', () => console.log(origin + (folder ? '' : ' (demo)')));
