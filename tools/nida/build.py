# -*- coding: utf-8 -*-
"""
Builds Resources/Nida/nida.json — the «نداء الإيمان» section (owner 2026-12-19).

Inputs:
  tools/nida/acts.json   the timed acts found in the owner's clean hadith collection (title, when, evidence ids, notes)
  <hadith dir>           the clean collection itself (xlsx files) — every evidence text is copied from it verbatim
  <platform>/data/quran.json   the Quran text the platform uses (same source as the sections' packs)

Usage:
  python -I tools/nida/build.py "<hadith dir>" "<platform dir>"

Nothing is deleted (owner: «لا تحذف شيء»): duplicates found by several readers are dropped only when they are the
same act in the same call. The super admin hides acts from the app (HiddenStore section «nida», key = act key).
"""
import hashlib, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.dirname(os.path.dirname(HERE))

# ---------------------------------------------------------------- calls
# rule: anchor (fajr sunrise dhuhr asr maghrib isha lastThird bedtime waking), offset minutes,
#       weekdays (1 = Sunday … 7 = Saturday), hijriMonths, hijriDays, eve (fire the evening/day before the matching day)
P = lambda a, o=0, **k: dict(anchor=a, offset=o, **k)
CALLS = [
    # id, title, group, rules, quran refs, lead
    ('fajr', 'صلاة الفجر', 'day', [P('fajr')], [(17, 78)]),
    ('sabah', 'أذكار الصباح', 'day', [P('fajr', 30)], [(30, 17), (20, 130), (40, 55), (33, 42), (7, 205)]),
    ('shuruq', 'الشروق والإشراق', 'day', [P('sunrise', 15)], []),
    ('duha', 'الضحى', 'day', [P('dhuhr', -90)], []),
    ('dhuhr', 'صلاة الظهر', 'day', [P('dhuhr')], [(17, 78)]),
    ('asr', 'صلاة العصر', 'day', [P('asr')], [(2, 238)]),
    ('masaa', 'أذكار المساء', 'day', [P('asr', 30)], [(30, 17), (30, 18), (50, 39), (40, 55), (76, 25)]),
    ('maghrib', 'صلاة المغرب', 'day', [P('maghrib')], [(11, 114)]),
    ('isha', 'صلاة العشاء', 'day', [P('isha')], [(17, 78)]),
    ('daily-wird', 'ورد اليوم', 'day', [P('dhuhr', 60)], []),
    ('sleep', 'أذكار النوم', 'day', [P('bedtime')], [(39, 42)]),
    ('qiyam', 'قيام الليل', 'day', [P('lastThird')], [(17, 79), (73, 2), (73, 6), (32, 16), (51, 17), (39, 9), (3, 190)]),
    ('sahar', 'الوتر والسحر', 'day', [P('fajr', -30)], [(3, 17), (51, 18)]),
    ('waking', 'الاستيقاظ', 'day', [P('waking')], []),
    ('jumuah-morning', 'صباح الجمعة', 'week', [P('sunrise', 60, weekdays=[6])], [(62, 9)]),
    ('jumuah-prayer', 'صلاة الجمعة', 'week', [P('dhuhr', -60, weekdays=[6])], [(62, 9), (62, 10)]),
    ('jumuah-asr', 'ساعة الإجابة يوم الجمعة', 'week', [P('maghrib', -60, weekdays=[6])], []),
    ('monday', 'صيام الاثنين', 'week', [P('isha', 30, weekdays=[2], eve=True)], []),
    ('thursday', 'صيام الخميس', 'week', [P('isha', 30, weekdays=[5], eve=True)], []),
    ('wednesday', 'دعاء الأربعاء', 'week', [P('dhuhr', 30, weekdays=[4])], []),
    ('white-days', 'الأيام البيض', 'month', [P('isha', 30, hijriDays=[13, 14, 15], eve=True)], []),
    ('new-month', 'دخول الشهر الهجري', 'month', [P('fajr', 30, hijriDays=[1])], []),
    ('sacred-months', 'الأشهر الحرم', 'year', [P('fajr', 40, hijriMonths=[1, 7, 11, 12], hijriDays=[1])], [(9, 36)]),
    ('muharram', 'شهر الله المحرم', 'year', [P('fajr', 40, hijriMonths=[1], hijriDays=[1])], []),
    ('ashura', 'تاسوعاء وعاشوراء', 'year', [P('isha', 30, hijriMonths=[1], hijriDays=[9, 10], eve=True)], []),
    ('rajab-end', 'ترائي هلال شعبان', 'year', [P('maghrib', 0, hijriMonths=[7], hijriDays=[29])], []),
    ('shaban', 'شعبان', 'year', [P('fajr', 40, hijriMonths=[8], hijriDays=[1])], []),
    ('shaban-mid', 'ليلة النصف من شعبان', 'year', [P('maghrib', 10, hijriMonths=[8], hijriDays=[14])], []),
    ('ramadan-hilal', 'ترائي هلال رمضان', 'year', [P('maghrib', 0, hijriMonths=[8], hijriDays=[29])], [(2, 185)]),
    ('ramadan-enter', 'دخول رمضان', 'year', [P('maghrib', 20, hijriMonths=[9], hijriDays=[1], eve=True)], [(2, 183), (2, 185)]),
    ('ramadan-suhoor', 'السحور', 'year', [P('fajr', -40, hijriMonths=[9])], [(2, 187)]),
    ('ramadan-iftar', 'الإفطار', 'year', [P('maghrib', -10, hijriMonths=[9])], []),
    ('ramadan-taraweeh', 'التراويح', 'year', [P('isha', 15, hijriMonths=[9])], []),
    ('ramadan-last10', 'العشر الأواخر وليلة القدر', 'year', [P('lastThird', 0, hijriMonths=[9], hijriDays=list(range(21, 31)))],
     [(97, 1), (97, 2), (97, 3), (97, 4), (97, 5)]),
    ('zakat-fitr', 'زكاة الفطر', 'year', [P('isha', 0, hijriMonths=[9], hijriDays=[28, 29])], []),
    ('eid-fitr', 'عيد الفطر', 'year', [P('fajr', 15, hijriMonths=[10], hijriDays=[1])], [(2, 185)]),
    ('shawwal-six', 'ست من شوال', 'year', [P('isha', 30, hijriMonths=[10], hijriDays=[2, 9, 16], eve=True)], []),
    ('dhulhijja-enter', 'عشر ذي الحجة', 'year', [P('maghrib', 10, hijriMonths=[12], hijriDays=[1], eve=True)], [(89, 1), (89, 2), (22, 28)]),
    ('arafah-fast', 'صيام عرفة', 'year', [P('isha', 30, hijriMonths=[12], hijriDays=[9], eve=True)], []),
    ('arafah-day', 'يوم عرفة', 'year', [P('dhuhr', 0, hijriMonths=[12], hijriDays=[9])], []),
    ('takbir-muqayyad', 'التكبير بعد الصلوات', 'year', [P('fajr', 5, hijriMonths=[12], hijriDays=[9, 10, 11, 12, 13])], [(2, 203)]),
    ('eid-adha', 'عيد الأضحى', 'year', [P('fajr', 15, hijriMonths=[12], hijriDays=[10])], [(108, 2)]),
    ('tashreeq', 'أيام التشريق', 'year', [P('fajr', 40, hijriMonths=[12], hijriDays=[11, 12, 13])], [(2, 203)]),
]

# act index (acts.json order) → calls; then duplicates of the same act inside a call are dropped
ASSIGN_FIX = {
    11: ['shuruq'], 46: [], 136: ['waking'], 148: ['qiyam'], 202: ['sacred-months'], 51: ['masaa'],
    94: ['maghrib'],
}
DROP = {66, 80, 186, 187, 95, 97, 169, 164, 87, 165, 14, 232, 159, 172, 173, 147, 145, 141, 140, 139, 92, 91, 102, 224, 223}
EID_BOTH = {235, 239, 240, 241, 242, 243, 244, 245, 246}
# caution index → call (None = dropped as a duplicate of another caution)
CAUTION_CALL = {0: 'fajr', 1: 'shuruq', 2: 'dhuhr', 3: 'asr', 4: 'shuruq', 5: None, 6: 'asr', 7: 'asr', 8: 'asr', 9: 'all',
                10: 'jumuah-prayer', 11: 'isha', 12: 'masaa', 13: 'sahar', 14: 'sahar', 15: 'qiyam', 16: 'qiyam', 17: 'sleep',
                18: 'jumuah-morning', 19: 'jumuah-morning', 20: 'jumuah-prayer', 21: 'jumuah-prayer', 22: 'jumuah-prayer',
                23: 'jumuah-prayer', 24: 'jumuah-prayer', 25: None, 26: 'shaban-mid', 27: 'ramadan-hilal', 28: 'sacred-months',
                29: 'sacred-months', 30: None, 31: 'white-days', 32: None, 33: 'ramadan-hilal', 34: 'ramadan-suhoor',
                35: 'eid-fitr', 36: 'eid-adha', 37: 'tashreeq', 38: 'eid-adha', 39: 'arafah-fast'}
PRAYERS = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']


def call_of(i, a):
    """The first assignment pass (the same rules that produced the review list), then ASSIGN_FIX."""
    if i in ASSIGN_FIX:
        return ASSIGN_FIX[i]
    if i in EID_BOTH:
        return ['eid-fitr', 'eid-adha']
    s, sl, T = str(a.get('schedule') or ''), a.get('slot'), a.get('title') or ''
    when = a.get('when') or ''
    if sl == 'ramadan':
        if 'هلال' in T: return ['ramadan-hilal']
        if 'السحور' in T: return ['ramadan-suhoor']
        if 'تفطير' in T or ('الفطر' in T and 'زكاة' not in T): return ['ramadan-iftar']
        if 'زكاة الفطر' in T: return ['zakat-fitr']
        if 'العشاء' in T or 'قيام رمضان' in T: return ['ramadan-taraweeh']
        if any(w in T for w in ['العشر', 'ليلة القدر', 'سبع وعشرين', 'الاعتكاف']): return ['ramadan-last10']
        if 'قضاء' in T: return ['shaban']
        return ['ramadan-enter']
    if sl == 'eid':
        if 'زكاة الفطر' in T: return ['zakat-fitr']
        if 'الأضحى' in T: return ['eid-adha']
        return ['eid-fitr']
    if sl == 'dhulhijja':
        if 'المقي' in T: return ['takbir-muqayyad']
        if 'عرفة' in T and 'صيام' in T: return ['arafah-fast']
        if 'عرفة' in T: return ['arafah-day']
        if 'التشريق' in T: return ['tashreeq']
        if 'الأضحية' in T: return ['eid-adha']
        return ['dhulhijja-enter']
    if 'hijri_range:12' in s or 'after_prayers:hijri:12' in s:
        return ['takbir-muqayyad']
    if sl == 'shawwal': return ['shawwal-six']
    if sl == 'shaban':
        if 'هلال' in T: return ['rajab-end']
        if 'النصف' in T: return ['shaban-mid']
        return ['shaban']
    if sl == 'muharram':
        if 'التاسع' in T or 'عاشوراء' in T: return ['ashura']
        if 'دخول السنة' in T: return ['new-month', 'muharram']
        return ['muharram']
    if sl == 'rajab_sacred': return ['sacred-months']
    if sl == 'white_days': return ['white-days']
    if s.startswith('weekday:fri') or sl == 'friday':
        if 'maghrib:-60' in s: return ['jumuah-asr']
        if ':fajr' in s or 'الكهف' in T or 'الصلاة على النبي' in T or 'dhuhr:-1' in s or 'night_before' in s:
            return ['jumuah-morning']
        return ['jumuah-prayer']
    if 'weekday:mon' in s or 'weekday:thu' in s or sl == 'mon_thu' or 'hijri_weekday' in s:
        if 'الأربعاء' in T: return ['wednesday']
        if 'أول اثنين' in T: return ['white-days']
        if 'الخميس' in T and 'الاثنين' not in T: return ['thursday']
        if 'الاثنين والخميس' in T or 'mon,thu' in s: return ['monday', 'thursday']
        return ['monday']
    if 'night_waking' in s: return ['qiyam']
    if sl == 'waking': return ['waking']
    if sl == 'sleep' or 'bedtime' in s: return ['sleep']
    if s == 'user_time':
        if any(w in T + when for w in ['استيقظ', 'تعار', 'الاستيقاظ', 'تضور', 'تحرك']): return ['qiyam']
        if any(w in when for w in ['النوم', 'الفراش', 'المضجع']): return ['sleep']
        return ['daily-wird']
    if 'last_third' in s or 'night:middle' in s: return ['qiyam']
    if 'before_fajr' in s: return ['sahar']
    if 'first_third' in s: return ['isha']
    if sl == 'duha' or 'sunrise' in s:
        if 'الإشراق' in T: return ['shuruq']
        return ['duha']
    if sl == 'sabah_masaa':
        if 'fajr' in s and ('asr' in s or 'maghrib' in s): return ['sabah', 'masaa']
        if 'fajr' in s: return ['sabah']
        return ['masaa']
    if 'prayer:all' in s or sl in ('adhan', 'after_salah'):
        if 'dhuhr|maghrib|isha' in s: return ['dhuhr', 'maghrib', 'isha']
        if 'prayer:fajr' in s: return ['fajr']
        if 'prayer:maghrib' in s: return ['maghrib']
        return ['all']
    for p in PRAYERS:
        if f'prayer:{p}' in s:
            if p == 'fajr' and 'prayer:maghrib' in s: return ['fajr', 'maghrib']
            if p == 'dhuhr' and re.search(r'dhuhr:-(30|90|120)', s): return ['duha']
            return [p]
    raise SystemExit(f'act {i} not assigned: {T}')


def key_of(title):
    return 'n-' + hashlib.sha1(title.encode('utf-8')).hexdigest()[:10]


COUNT_WORDS = [(r'مائة|مئة', 100), (r'ثلاثًا وثلاثين|ثلاثا وثلاثين', 33), (r'سبع مرات|سبعًا', 7),
               (r'عشر مرات|عشرًا', 10), (r'ثلاث مرات|ثلاثًا', 3)]


def count_of(a):
    if a.get('kind') not in ('ذكر', 'دعاء'):
        return None
    t = a.get('title') or ''
    for pat, n in COUNT_WORDS:
        if re.search(pat, t):
            return n
    return None


SAHABA = re.compile(r'أثر|موقوف|غير مرفوع|من فعل|فعل ابن|فعل الصحابة|آثار')


def load_hadith(dirpath):
    import openpyxl
    out = {}
    for f in sorted(os.listdir(dirpath)):
        if not f.endswith('.xlsx') or f.startswith('_') or f.startswith('~$'):
            continue
        wb = openpyxl.load_workbook(os.path.join(dirpath, f), read_only=True)
        for ws in wb:
            it = ws.iter_rows(values_only=True)
            h = [str(x) if x is not None else '' for x in next(it)]
            for r in it:
                if not r or not r[0]:
                    continue
                d = {h[i]: (r[i] if i < len(r) else None) for i in range(len(h))}
                hid = d.get('معرف الحديث')
                if hid:
                    out[str(hid)] = d
    return out


def evidence(h, hid):
    r = h[hid]
    text = str(r.get('نص الحديث') or '').strip()
    text = re.sub(r'^-\s*', '', text)   # the list dash of the collection, not part of the text
    return {
        'id': hid,
        'text': text,
        'narrator': (r.get('الراوي') or None),
        'source': (r.get('المصدر') or None),
        'num': (str(r.get('الصفحة أو الرقم')) if r.get('الصفحة أو الرقم') is not None else None),
        'grade': (r.get('خلاصة حكم المحدث') or None),
        'verdict': (r.get('المحدث') or None),
    }


def main():
    hadith_dir, platform = sys.argv[1], sys.argv[2]
    src = json.load(open(os.path.join(HERE, 'acts.json'), encoding='utf-8'))
    acts, cautions = src['acts'], src['cautions']
    quran = {s['no']: s for s in json.load(open(os.path.join(platform, 'data', 'quran.json'), encoding='utf-8'))['surahs']}
    h = load_hadith(hadith_dir)

    by_call = {c[0]: [] for c in CALLS}
    by_call['all'] = []
    for i, a in enumerate(acts):
        if i in DROP:
            continue
        for c in call_of(i, a):
            by_call[c].append(i)

    missing = set()
    def act_json(i):
        a = acts[i]
        ev = [e for e in (a.get('evidence') or []) if e in h]
        missing.update(e for e in (a.get('evidence') or []) if e not in h)
        note = a.get('note') or ''
        o = {'key': key_of(a['title']), 'title': a['title'], 'when': a.get('when') or '', 'kind': a.get('kind') or '',
             'evidence': [evidence(h, e) for e in ev]}
        n = count_of(a)
        if n: o['count'] = n
        if SAHABA.search(note) or SAHABA.search(a['title']): o['sahaba'] = True
        if note: o['review'] = note   # shown to the super admin only (the readers' remark, not content)
        return o

    def caution_json(ci, c):
        ev = [e for e in (c.get('evidence') or []) if e in h]
        return {'key': key_of('تنبيه:' + c['title']), 'title': c['title'], 'when': c.get('when') or '',
                'evidence': [evidence(h, e) for e in ev[:2]]}

    caut = {}
    for ci, c in enumerate(cautions):
        cc = CAUTION_CALL.get(ci, 'MISSING')
        if cc == 'MISSING':
            raise SystemExit(f'caution {ci} not assigned')
        if cc:
            caut.setdefault(cc, []).append(caution_json(ci, c))

    calls = []
    for cid, title, group, rules, qrefs in CALLS:
        q = [{'s': s, 'a': a, 'sura': quran[s]['name'], 'text': quran[s]['ayat'][str(a)]} for s, a in qrefs]
        calls.append({'id': cid, 'title': title, 'group': group, 'rules': rules, 'quran': q,
                      'acts': [act_json(i) for i in by_call[cid]], 'cautions': caut.get(cid, [])})
    out = {
        'schema': 1,
        'title': 'نداء الإيمان',
        'source': 'الأحاديث الصحيحة والحسنة بلا تكرار (النسخة النظيفة) + القرآن',
        # at every prayer: answering the call, the dhikr after the prayer (shown inside each prayer's call)
        'atEveryPrayer': {'acts': [act_json(i) for i in by_call['all']], 'cautions': caut.get('all', [])},
        'calls': calls,
    }
    keys = [x['key'] for c in calls for x in c['acts']] + [x['key'] for x in out['atEveryPrayer']['acts']]
    path = os.path.join(APP, 'Resources', 'Nida', 'nida.json')
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(out, f, ensure_ascii=False, separators=(',', ':'))
    nacts = len(set(keys))
    print(f'calls {len(calls)}, acts {nacts}, cautions {sum(len(v) for v in caut.values())}, '
          f'missing evidence {len(missing)}, bytes {os.path.getsize(path)}')


if __name__ == '__main__':
    main()
