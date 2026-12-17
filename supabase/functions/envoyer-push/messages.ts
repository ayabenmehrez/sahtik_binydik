type Texte = { titre: string; corps: string };
type Message = { fr: Texte; ar: Texte };

const M: Record<string, Message> = {
  reservation_nouvelle: {
    fr: { titre: 'Nouvelle réservation', corps: 'Un client a réservé des médicaments.' },
    ar: { titre: 'حجز جديد', corps: 'قام زبون بحجز أدوية.' } },
  reservation_rappel: {
    fr: { titre: 'Réservation en attente', corps: 'Une réservation attend votre réponse.' },
    ar: { titre: 'حجز في الانتظار', corps: 'حجز ينتظر ردّك.' } },
  reservation_expiree: {
    fr: { titre: 'Réservation expirée', corps: 'Une réservation a expiré sans réponse.' },
    ar: { titre: 'انتهت صلاحية الحجز', corps: 'انتهت صلاحية حجز دون رد.' } },
  reservation_retrait_non_effectue: {
    fr: { titre: 'Retrait non effectué', corps: 'Une réservation a été annulée faute de retrait.' },
    ar: { titre: 'لم يتم الاستلام', corps: 'أُلغي حجز لعدم استلامه.' } },
  reservation_annulee_client: {
    fr: { titre: 'Réservation annulée', corps: 'Un client a annulé sa réservation.' },
    ar: { titre: 'تم إلغاء الحجز', corps: 'ألغى زبون حجزه.' } },
  reservation_a_risque: {
    fr: { titre: 'Réservation à risque', corps: 'Le stock ne couvre plus une réservation.' },
    ar: { titre: 'حجز في خطر', corps: 'المخزون لم يعد يغطي حجزًا.' } },
  reservation_confirmee: {
    fr: { titre: 'Réservation confirmée', corps: 'Votre réservation est prête à être retirée.' },
    ar: { titre: 'تم تأكيد الحجز', corps: 'حجزك جاهز للاستلام.' } },
  reservation_refusee: {
    fr: { titre: 'Réservation refusée', corps: "Votre réservation n'a pas pu être honorée." },
    ar: { titre: 'تم رفض الحجز', corps: 'تعذّر تلبية حجزك.' } },
  reservation_modifiee: {
    fr: { titre: 'Réservation modifiée', corps: "Une partie de votre réservation n'est plus disponible." },
    ar: { titre: 'تم تعديل الحجز', corps: 'جزء من حجزك لم يعد متوفرًا.' } },
  reservation_rappel_retrait: {
    fr: { titre: 'Pensez à retirer votre réservation', corps: 'Votre réservation vous attend en pharmacie.' },
    ar: { titre: 'تذكير بالاستلام', corps: 'حجزك في انتظارك بالصيدلية.' } },
  reservation_annulee_pharmacie: {
    fr: { titre: 'Réservation annulée', corps: 'La pharmacie a annulé votre réservation.' },
    ar: { titre: 'تم إلغاء الحجز', corps: 'ألغت الصيدلية حجزك.' } },
  retour_stock: {
    fr: { titre: 'Produit de nouveau disponible', corps: 'Un médicament que vous attendiez est de retour en stock.' },
    ar: { titre: 'المنتج متوفر من جديد', corps: 'دواء كنت تنتظره عاد إلى المخزون.' } },
  alerte_stock_bas: {
    fr: { titre: 'Stock bas', corps: 'Un produit arrive bientôt en rupture.' },
    ar: { titre: 'مخزون منخفض', corps: 'منتج على وشك النفاد.' } },
  alerte_rupture: {
    fr: { titre: 'Rupture de stock', corps: 'Un produit est en rupture.' },
    ar: { titre: 'نفاد المخزون', corps: 'منتج نفد من المخزون.' } },
  alerte_expiration_90: {
    fr: { titre: 'Expiration proche', corps: 'Des lots expirent dans les prochains mois.' },
    ar: { titre: 'اقتراب انتهاء الصلاحية', corps: 'دفعات ستنتهي صلاحيتها قريبًا.' } },
  alerte_expiration_30: {
    fr: { titre: 'Expiration imminente', corps: 'Des lots expirent dans moins de 30 jours.' },
    ar: { titre: 'انتهاء صلاحية وشيك', corps: 'دفعات تنتهي صلاحيتها خلال أقل من 30 يومًا.' } },
  alerte_lot_bloque: {
    fr: { titre: 'Lot bloqué', corps: 'Un lot a été bloqué avant son expiration.' },
    ar: { titre: 'دفعة محظورة', corps: 'تم حظر دفعة قبل انتهاء صلاحيتها.' } },
  alerte_lot_expire: {
    fr: { titre: 'Lot expiré', corps: 'Un lot est expiré et ne peut plus être vendu.' },
    ar: { titre: 'دفعة منتهية الصلاحية', corps: 'دفعة انتهت صلاحيتها ولا يمكن بيعها.' } },
  alerte_rappel_faible_stock: {
    fr: { titre: 'Stock à surveiller', corps: 'Un produit a un stock faible.' },
    ar: { titre: 'مخزون يستدعي المتابعة', corps: 'منتج مخزونه ضعيف.' } },
  caisse_a_corriger: {
    fr: { titre: 'Caisse à vérifier', corps: 'Un événement de caisse demande votre attention.' },
    ar: { titre: 'الصندوق يحتاج مراجعة', corps: 'حدث في الصندوق يتطلب انتباهك.' } },
  rdv_demande: {
    fr: { titre: 'Nouvelle demande de rendez-vous', corps: 'Un patient souhaite prendre rendez-vous.' },
    ar: { titre: 'طلب موعد جديد', corps: 'مريض يرغب في حجز موعد.' } },
  rdv_confirme: {
    fr: { titre: 'Rendez-vous confirmé', corps: 'Votre rendez-vous est confirmé.' },
    ar: { titre: 'تم تأكيد الموعد', corps: 'تم تأكيد موعدك.' } },
  rdv_refuse: {
    fr: { titre: 'Rendez-vous refusé', corps: "Votre demande de rendez-vous n'a pas été acceptée." },
    ar: { titre: 'تم رفض الموعد', corps: 'لم يتم قبول طلب موعدك.' } },
  rdv_contre_proposition: {
    fr: { titre: 'Nouvel horaire proposé', corps: 'Le médecin vous propose un autre horaire.' },
    ar: { titre: 'اقتراح موعد جديد', corps: 'اقترح الطبيب موعدًا آخر.' } },
  rdv_contre_proposition_reponse: {
    fr: { titre: 'Réponse à votre proposition', corps: "Le patient a répondu à votre proposition d'horaire." },
    ar: { titre: 'ردّ على اقتراحك', corps: 'ردّ المريض على الموعد المقترح.' } },
  rdv_annule_patient: {
    fr: { titre: 'Rendez-vous annulé', corps: 'Un patient a annulé son rendez-vous.' },
    ar: { titre: 'تم إلغاء الموعد', corps: 'ألغى مريض موعده.' } },
  rdv_annule_medecin: {
    fr: { titre: 'Rendez-vous annulé', corps: 'Le médecin a annulé votre rendez-vous.' },
    ar: { titre: 'تم إلغاء الموعد', corps: 'ألغى الطبيب موعدك.' } },
  rdv_expire: {
    fr: { titre: 'Demande expirée', corps: 'Une demande de rendez-vous a expiré sans réponse.' },
    ar: { titre: 'انتهت صلاحية الطلب', corps: 'انتهت صلاحية طلب موعد دون رد.' } },
  rdv_rappel: {
    fr: { titre: 'Rappel de rendez-vous', corps: 'Vous avez un rendez-vous dans les prochaines 24 heures.' },
    ar: { titre: 'تذكير بالموعد', corps: 'لديك موعد خلال الـ24 ساعة القادمة.' } },
  soin_demande_recue: {
    fr: { titre: 'Nouvelle demande de soin', corps: 'Une demande de soin à domicile attend votre réponse.' },
    ar: { titre: 'طلب رعاية جديد', corps: 'طلب رعاية منزلية ينتظر ردّك.' } },
  soin_acceptee: {
    fr: { titre: 'Soin accepté', corps: 'Un infirmier a accepté votre demande.' },
    ar: { titre: 'تم قبول الرعاية', corps: 'قبل ممرض طلبك.' } },
  soin_refusee: {
    fr: { titre: 'Soin refusé', corps: "Votre demande de soin n'a pas été acceptée." },
    ar: { titre: 'تم رفض الرعاية', corps: 'لم يتم قبول طلب الرعاية.' } },
  soin_contre_proposition: {
    fr: { titre: 'Nouvel horaire proposé', corps: 'Un infirmier vous propose un autre horaire.' },
    ar: { titre: 'اقتراح موعد جديد', corps: 'اقترح ممرض موعدًا آخر.' } },
  soin_contre_proposition_reponse: {
    fr: { titre: 'Réponse à votre proposition', corps: 'Le patient a répondu à votre proposition.' },
    ar: { titre: 'ردّ على اقتراحك', corps: 'ردّ المريض على اقتراحك.' } },
  soin_annulee: {
    fr: { titre: 'Soin annulé', corps: 'Un soin à domicile a été annulé.' },
    ar: { titre: 'تم إلغاء الرعاية', corps: 'تم إلغاء رعاية منزلية.' } },
  soin_desistement: {
    fr: { titre: "Désistement de l'infirmier", corps: 'Votre infirmier ne peut plus assurer le soin.' },
    ar: { titre: 'انسحاب الممرض', corps: 'لم يعد الممرض قادرًا على تقديم الرعاية.' } },
  soin_visite_en_route: {
    fr: { titre: "L'infirmier est en route", corps: 'Votre infirmier est en chemin.' },
    ar: { titre: 'الممرض في الطريق', corps: 'ممرضك في طريقه إليك.' } },
  soin_visite_reportee: {
    fr: { titre: 'Visite reportée', corps: "L'horaire de votre visite a changé." },
    ar: { titre: 'تم تأجيل الزيارة', corps: 'تغيّر موعد زيارتك.' } },
  soin_expiree: {
    fr: { titre: 'Demande expirée', corps: 'Votre demande de soin a expiré sans réponse.' },
    ar: { titre: 'انتهت صلاحية الطلب', corps: 'انتهت صلاحية طلب الرعاية دون رد.' } },
};

export function messagePush(type: string, langue: string): Texte {
  const m = M[type];
  if (!m) {
    return langue === 'ar'
      ? { titre: 'HealthConnect', corps: 'لديك إشعار جديد.' }
      : { titre: 'HealthConnect', corps: 'Vous avez une nouvelle notification.' };
  }
  return langue === 'ar' ? m.ar : m.fr;
}