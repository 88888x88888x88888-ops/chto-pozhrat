import '../models/models.dart';

/// Verified collection of 15 culinary secrets extracted from the family's Threads threads.
const List<CulinarySecret> kCulinarySecrets = [
  CulinarySecret(
    id: 'sec_roll_hot_milk',
    title: 'Бисквитный рулет без единой трещины',
    topic: 'baking',
    shortRule:
        'Добавьте 60 мл горячего молока в тесто, остужайте рулет верхом вниз и сворачивайте в полотенце с сахарной пудрой.',
    details:
        'Горячее молоко делает бисквит эластичным, а охлаждение «вниз лицом» на решётке не даёт коржу пересохнуть сверху. Сворачивать удобно тёплым через чистое полотенце, припудренное сахарной пудрой.',
    sourceAuthor: '@alena_rst (Gw_xmyT-a)',
    relatedRecipeIds: ['rec_biscuit_roll'],
    isPlusPack: false,
  ),
  CulinarySecret(
    id: 'sec_crispy_potato',
    title: 'Идеально хрустящий картофель без разваливания',
    topic: 'sides',
    shortRule:
        'Проварите нарезанный картофель ровно 3 минуты, обваляйте в масле со специями и жарьте 5 минут на сильном огне.',
    details:
        'Короткое бланширование смывает лишний крахмал с поверхности и сразу создаёт тонкую корочку внутри, поэтому на сильном огне или в духовке дольки становятся хрустящими снаружи и мягкими внутри. Альтернатива от @gapalchik: чуть отваренный картофель смешать с растительным маслом и кукурузным крахмалом — при жарке образуется фирменная хрустящая корочка.',
    sourceAuthor: 'FTOxGgO2r',
    relatedRecipeIds: ['rec_potato_zrazy'],
    isPlusPack: false,
  ),
  CulinarySecret(
    id: 'sec_sous_vide_chicken',
    title: 'Сочная куриная грудка «псевдо су-вид» без термометра',
    topic: 'meat',
    shortRule:
        'Посолите грудку за 15 минут, заверните со специями в фольгу, прокипятите 5 минут и оставьте под крышкой ещё на 40 минут.',
    details:
        'После 5 минут кипения огонь полностью выключают, не открывая крышку. Грудка мягко доходит до безопасной температуры и остаётся невероятно сочной для салатов и бутербродов.',
    sourceAuthor: 'FTOxGgO2r',
    relatedRecipeIds: ['rec_chicken_veg_bake', 'rec_salad_chicken_mushrooms'],
    isPlusPack: false,
  ),
  CulinarySecret(
    id: 'sec_borscht_color',
    title: '3 способа сохранить ярко-бордовый цвет борща',
    topic: 'soups',
    shortRule:
        'Добавьте кислоту (лимон или уксус) в зажарку ИЛИ киньте сырую соломку свёклы за 7 минут до конца и дайте настояться.',
    details:
        'Свекольный пигмент бетанин разрушается при долгом кипении в щелочной среде. Лимонный сок, томатная паста с каплей уксуса или поздняя добавка соломки сохраняют насыщенный рубиновый оттенок.',
    sourceAuthor: 'FTOxGgO2r',
    relatedRecipeIds: ['rec_borscht'],
    isPlusPack: false,
  ),
  CulinarySecret(
    id: 'sec_cabbage_freeze',
    title: 'Листья для голубцов без варки и ошпаривания кочана',
    topic: 'prep',
    shortRule:
        'Заморозьте целый кочан капусты на сутки, затем разморозьте сутки в холодильнике — листья сами снимутся мягкими.',
    details:
        'Клеточные стенки при заморозке-оттаивании размягчаются равномерно, кочан не нужно крутить в кипятке и обжигать пальцы. Подходит и для заготовки голубцов впрок.',
    sourceAuthor: 'FTOxGgO2r',
    relatedRecipeIds: [],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_meat_defrost',
    title: 'Быстрая бережная разморозка мяса',
    topic: 'meat',
    shortRule:
        'Погрузите мясо в пакете (или куском) в холодную воду, добавив 2–3 ст. л. соли.',
    details:
        'Соль понижает точку замерзания воды и ускоряет теплообмен — мясо оттаивает в разы быстрее, чем на воздухе, и не теряет мясной сок как в микроволновке.',
    sourceAuthor: 'FTOxGgO2r',
    relatedRecipeIds: ['rec_braised_beef_beer', 'rec_turkey_cutlets'],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_crepe_conveyor',
    title: 'Конвейер блинов на двух сковородах',
    topic: 'breakfast',
    shortRule:
        'Пеките первую сторону на блинной сковороде, а переворачивайте дожариваться на вторую — дело пойдёт в 2 раза быстрее.',
    details:
        'Пока допекается обратная сторона блина на второй сковороде, на первой сразу наливается новый половник теста. Гора тонких блинов на семью печется за 15 минут.',
    sourceAuthor: 'FTOxGgO2r',
    relatedRecipeIds: ['rec_crepes_hot_milk'],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_fluffy_oladyi',
    title: 'Пышные оладьи, которые не опадают на сковороде',
    topic: 'breakfast',
    shortRule:
        'После замеса с содой/разрыхлителем оставьте тесто на 5 минут и БОЛЬШЕ НЕ ПЕРЕМЕШИВАЙТЕ.',
    details:
        'Пузырьки углекислого газа уже сформировались в густом тесте: берите его аккуратно ложкой с самого края миски и жарьте под крышкой на тихом огне.',
    sourceAuthor: 'D-IvubTrH',
    relatedRecipeIds: ['rec_fluffy_oladyi', 'rec_oatmeal_banana'],
    isPlusPack: false,
  ),
  CulinarySecret(
    id: 'sec_tomato_seeds',
    title: 'Чтобы праздничный салат с томатами «не плыл»',
    topic: 'salads',
    shortRule:
        'Перед нарезкой вырежьте у помидоров водянистую сердцевину с семечками — салат останется сухим и упругим даже наутро.',
    details:
        'Вся лишняя влага в слоёных и майонезных салатах (например, «Красное море») даётся именно из семенных камер томата. Оставляйте только плотную мясистую стенку.',
    sourceAuthor: 'FOz5q5PTP',
    relatedRecipeIds: ['rec_salad_red_sea', 'rec_greek_salad'],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_sausage_cut',
    title: 'Жареная колбаса ровными кружочками без «шапочки»',
    topic: 'breakfast',
    shortRule:
        'Сделайте один радиальный надрез ножом от края до центра кружочка — при жарке он останется идеально плоским.',
    details:
        'При нагревании край кружка сжимается быстрее середины и выгибает колбасу куполом, оставляя центр бледным. Радиальный надрез снимает натяжение, и ломтик подрумянивается целиком.',
    sourceAuthor: '@jenechka1804 (Dp4EYdPmU)',
    relatedRecipeIds: [],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_sunny_egg',
    title: 'Глазунья с кремовым желтком и плотным белком',
    topic: 'breakfast',
    shortRule:
        'Жарьте яичницу строго на минимальном огне без торопливости — белок схватится целиком, а желток не пересохнет.',
    details:
        'Высокая температура моментально пересушивает тонкий белок с краёв и превращает края в резину, пока желток сырой или свернувшийся. Тихий нагрев даёт ресторанную текстуру.',
    sourceAuthor: '@mastermonogram (Dp4EYdPmU)',
    relatedRecipeIds: ['rec_omelet_cottage', 'rec_bulgur_pesto_poached'],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_brussels_butter',
    title: 'Как убрать горечь у брюссельской капусты',
    topic: 'sides',
    shortRule:
        'Предварительно бланшируйте кочанчики в подсоленной воде или готовьте со сливочным маслом — оно полностью убирает горечь.',
    details:
        'Сливочное масло и короткое приваривание с солью нейтрализуют горчинку капусты и раскрывают её сладковатый ореховый вкус даже для детей.',
    sourceAuthor: '@yankin_ya (FJOgBkZ5c)',
    relatedRecipeIds: ['rec_cauliflower_batter'],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_ukha_egg',
    title: 'Секрет мягкой бархатистой ухи от бабушки',
    topic: 'soups',
    shortRule:
        'Вмешайте в самом конце варки одно взболтанное сырое яйцо — оно смягчает резкий рыбный вкус и делает бульон нежным.',
    details:
        'Яйцо тонкой нитью сворачивается в горячем (не бурлящем) бульоне, собирает микрочастицы и округляет вкус рыбы и специй.',
    sourceAuthor: '@z_polyakova (GqBo4SKjV)',
    relatedRecipeIds: ['rec_chicken_noodle_soup', 'rec_world_soups_pack'],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_bread_bag',
    title: 'Хрустящий домашний хлеб без камня и парогенератора',
    topic: 'baking',
    shortRule:
        'Запекайте тесто в рукаве для запекания при 190 °C — пар удерживается внутри, а корочка получается тонкой и звонкой.',
    details:
        'Рукав создаёт эффект пекарской камеры с паром в первые 25 минут подъёма, а за 10 минут до конца пакет можно надрезать для усиления румяности.',
    sourceAuthor: 'EB_f0PBXe',
    relatedRecipeIds: ['rec_bread_baking_bag'],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_quiche_fork_and_prep',
    title: 'Сухое дно киша и заготовки зелени/соусов в морозилке',
    topic: 'prep',
    shortRule:
        'Наколите слоёное тесто вилкой до начинки, используйте охлаждённую начинку без лишнего сока; шпинатный соус и зелень удобно замораживать порциями.',
    details:
        'Чтобы низ открытого пирога не размок, корж перед заливкой накалывают и можно припорошить парой щепоток крахмала. Варёную гречку/рис, нарезанную ножницами зелень и томлёную говядину удобно раскладывать плоскими пакетами в морозилку.',
    sourceAuthor: '@_ivan.gladkikh_mn + FTOxGgO2r',
    relatedRecipeIds: ['rec_quiche_chicken_mushrooms', 'rec_pasta_spinach_tuna', 'rec_braised_beef_beer'],
    isPlusPack: true,
  ),
  CulinarySecret(
    id: 'sec_beef_velveting',
    title: 'Бархатная говядина как в азиатском кафе (velveting)',
    topic: 'meat',
    shortRule:
        'Нарежьте говядину поперёк волокон (3–4 мм), замаринуйте на 15–20 мин в ¼ ч. л. соды + соевый соус + крахмал + масло, затем промойте от соды и обсушите. Без соды: яичный белок + крахмал или немного киви.',
    details:
        'Классический приём «velveting» от @sabina.sunday: сода размягчает мышечные волокна, а быстрая промывка перед жаркой полностью убирает её привкус; повторный лёгкий слой крахмала и масла даёт нежную корочку при быстрой жарке порциями. Варианты из комментариев ветки: без соды — маринад в яичном белке с кукурузным крахмалом и соевым соусом (@balgozhina9, @krasavtsevaiv), либо немного киви в маринаде (@gapalchik, главное не передержать, чтобы волокна не развалились).',
    sourceAuthor: '@sabina.sunday / @balgozhina9 / @gapalchik (QPgcpU2iQ)',
    relatedRecipeIds: ['rec_beef_wok_velveting'],
    isPlusPack: false,
  ),
  CulinarySecret(
    id: 'sec_frozen_mince_sheet_meatballs',
    title: 'Суп с фрикадельками за 10 минут без лепки: пласт фарша 1 см',
    topic: 'soups',
    shortRule:
        'Заморозьте заправленный специями фарш в пакете плоским пластом толщиной 1 см — перед варкой подмёрзший пласт за минуту режется ножом на ровные кубики-фрикадельки 1×1 см.',
    details:
        'Лайфхак @lady.sirius_ из ветки супов @sitniksss (55 лайков): смешайте свежий фарш с мелко натёртым луком, чесноком, солью и перцем, разложите по фасовочным или зип-пакетам и расплющите скалкой/ладонью в ровный пласт высотой 1 см. Когда нужно сварить суп, достаньте пакет из морозилки: пока закипает вода с картофелем, подмёрзший фарш без липких рук легко режется ножом на аккуратные кубики 1×1 см и сразу отправляется в кипящий бульон — через 10 минут суп готов.',
    sourceAuthor: '@lady.sirius_ / ветка @sitniksss (Dg2t1cgDY7a)',
    relatedRecipeIds: ['rec_classic_meatball_soup', 'rec_pp_chicken_meatball_soup'],
    isPlusPack: false,
  ),
  CulinarySecret(
    id: 'sec_dry_charred_veg_celery_broth',
    title: 'Ароматный янтарный бульон: лук и морковь на сухой сковороде + сельдерей',
    topic: 'soups',
    shortRule:
        'Припеките разрезанные вдоль луковицу и морковь без масла на сухой сковороде до тёмно-золотистых подпалин и положите в бульон вместе со стеблем сельдерея.',
    details:
        'Приём @alena___me из ветки супов @sitniksss: карамелизация природных сахаров лука и моркови на сухой чугунной или антипригарной сковороде запускает реакцию Майяра без лишнего жира, а стебель сельдерея собирает глубокий ресторанный букет любого куриного или мясного бульона.',
    sourceAuthor: '@alena___me / ветка @sitniksss (Dg3SwE2hoGX)',
    relatedRecipeIds: [
      'rec_chicken_noodle_soup',
      'rec_creamy_chicken_bean_mushroom_soup',
      'rec_beef_tongue_rice_tomato_soup',
    ],
    isPlusPack: false,
  ),
  CulinarySecret(
    id: 'sec_sushi_rice_balance',
    title: 'Золотая пропорция риса и заправки для домашних суши (1:1)',
    topic: 'sides',
    shortRule:
        'На 560 г короткозёрного риса (3 промывки, варка с водой 1:1 в рисоварке): 100 г чистого рисового уксуса без добавок + 3 ст. л. сахара без горки + 1 ч. л. соли.',
    details:
        'Проверенная формула @roxana_assanova: не бойтесь количества сахара в заправке — он не делает рис десертным, а гасит резкую кислотность уксуса, смягчает зерно и ярко раскрывает вкус красной рыбы и морепродуктов. Главное правило из комментариев автора: всегда берите чистый рисовый уксус без сахара и соли в составе, размешивая кристаллы до полного растворения пока варится рис.',
    sourceAuthor: '@roxana_assanova (Dg5J-i_lUTR)',
    relatedRecipeIds: [
      'rec_perfect_sushi_rice',
      'rec_lazy_sushi_terrine',
      'rec_sushi_tartlets_sriracha',
    ],
    isPlusPack: false,
  ),
  CulinarySecret(
    id: 'sec_burger_buns_cheat_sheet',
    title: 'Идеальные булочки для домашних бургеров: выбор теста и 4 правила мягкости',
    topic: 'baking',
    shortRule:
        'Тёплая жидкость 35–38 °C, мягкое масло в конце замеса, полная расстойка 40–50 мин и отдых под полотенцем 10 мин после духовки дают пуховую булочку с первого раза.',
    details:
        'Шпаргалка из 10 формул @bumreceptov под любую задачу: для классики — молочно-водные с кунжутом; для ресторанного глянца — сдобные Бриошь (180 °C); для смэш-бургеров и долгой мягкости на 3–4 дня — Картофельные (180 г пюре удерживают влагу); при аллергии на яйца — Молочные или Без яиц; для ПП — Цельнозерновые на меду; а если нет 2 часов на дрожжи — Быстрые на кефире с разрыхлителем за 30 минут без расстойки.',
    sourceAuthor: '@bumreceptov / @gu.lzar8925 (Dg5S_TeDflA)',
    relatedRecipeIds: [
      'rec_burger_buns_classic_sesame',
      'rec_burger_buns_brioche',
      'rec_burger_buns_milk',
      'rec_burger_buns_potato',
      'rec_burger_buns_wholegrain',
      'rec_burger_buns_cheese',
      'rec_burger_buns_garlic_herb',
      'rec_burger_buns_black_sesame',
      'rec_burger_buns_eggless',
      'rec_burger_buns_quick_kefir',
    ],
    isPlusPack: false,
  ),
];
