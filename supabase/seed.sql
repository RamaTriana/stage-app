-- Starter content for development and the pilot. Opportunities below are SAMPLE DATA (label them in the UI).
insert into modules (order_no, stage, title, content_md, min_pass_score, is_published) values
 (1, 'anxiety',      'Tenang di 30 detik pertama', 'Napas 4-4, kalimat pembuka yang dihafal, kontak mata ke tiga titik.', 65, true),
 (2, 'structure',    'Struktur PREP',              'Point – Reason – Example – Point untuk jawaban 60 detik.',              65, true),
 (3, 'delivery',     'Tempo dan jeda',             'Target 110–160 kata per menit; ganti filler dengan jeda diam.',         65, true),
 (4, 'storytelling', 'Cerita yang diingat',        'Konflik kecil, angka konkret, penutup yang kembali ke pembuka.',         65, true),
 (5, 'qa',           'Menjawab pertanyaan',        'Ulangi pertanyaan, jawab dengan PREP, akui batas jawaban.',              65, true),
 (6, 'impact',       'Penutup yang kuat',          'Satu ajakan jelas, satu kalimat yang bisa dikutip.',                    65, true);

insert into drills (module_id, title, drill_type, scenario, prompt_text, target_sec, language, is_published) values
 (1, 'Perkenalan 30 detik',        'impromptu', 'umum',             'Perkenalkan dirimu dan satu hal yang sedang kamu pelajari.', 30, 'id', true),
 (2, 'PREP: kenapa jurusanmu?',     'impromptu', 'interview',        'Jawab dengan PREP: kenapa kamu memilih jurusanmu?',          60, 'id', true),
 (3, 'Baca dengan jeda',            'script',    'presentasi_kelas', 'Bacakan paragraf berikut dengan jeda di setiap titik.',     60, 'id', true),
 (4, 'Cerita kegagalan kecil',      'impromptu', 'umum',             'Ceritakan satu kegagalan kecil dan apa pelajarannya.',      90, 'id', true),
 (5, 'Pertanyaan penguji',          'roleplay',  'sidang_skripsi',   'Penguji bertanya: kenapa kamu memilih metode ini?',         60, 'id', true),
 (6, 'Pitch 60 detik',              'roleplay',  'pitching',         'Pitch your project to a judge in 60 seconds.',              60, 'en', true),
 (6, 'MC opening',                  'roleplay',  'mc',               'Open a campus event and introduce the first speaker.',      45, 'en', true);

insert into stage_presets (name, audience_size, formality, reaction_profile, is_active) values
 ('Kelas kecil', 25, 'semi_formal', 'suportif', true),
 ('Sidang skripsi', 4, 'formal', 'kritis', true),
 ('Acara kampus', 200, 'santai', 'netral', true);

-- SAMPLE opportunities (replace with real items from pilot organizations; status published so the board is not empty)
insert into opportunities (title, category, organizer, description, min_level, min_campus_score, location, deadline, status) values
 ('[SAMPLE] Open call MC Dies Natalis', 'mc', 'Panitia Dies Natalis', 'Contoh data untuk pilot.', 'menengah', 60, 'Kampus', current_date + 20, 'published'),
 ('[SAMPLE] Study group public speaking', 'study_group', 'UKM Debat', 'Contoh data untuk pilot.', 'pemula', 0, 'Online', current_date + 30, 'published'),
 ('[SAMPLE] Presentasi program kerja', 'presentasi_organisasi', 'HIMA', 'Contoh data untuk pilot.', 'menengah', 55, 'Kampus', current_date + 25, 'published');
