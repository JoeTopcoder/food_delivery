import 'package:iconsax_flutter/iconsax_flutter.dart';

/// Icon aliases for the app.
///
/// In `iconsax_flutter` every glyph ships in two weights: the plain name
/// (solid) and a `_copy` twin (outline). The twins are not always the same
/// drawing — `radar`'s outline is `radar_1`'s solid — so check a pair renders
/// as one shape before using both weights.
class AppIcons {
  AppIcons._();

  // Bottom navigation — the bar's four tabs are drawn rather than set from
  // the font: see NavIcon in core/widgets/nav_icons.dart, which keeps them
  // one family. The ticket pair stays as the app's general booking glyph.
  static const ticketsActive = Iconsax.ticket_2;
  static const ticketsIdle = Iconsax.ticket_2_copy;

  // Common actions
  static const bell = Iconsax.notification_copy;
  static const back = Iconsax.arrow_left_2_copy;
  static const swap = Iconsax.arrow_swap_copy;
  static const roundTrip = Iconsax.arrow_2_copy;
  static const filter = Iconsax.setting_4_copy;
  static const more = Iconsax.more_copy;
  static const search = Iconsax.search_normal_1_copy;
  static const calendar = Iconsax.calendar_1_copy;
  static const clock = Iconsax.clock_copy;
  static const plane = Iconsax.airplane;
  static const planeOutline = Iconsax.airplane_copy;
  static const takeoff = Iconsax.arrow_up_3_copy;
  static const landing = Iconsax.arrow_down_2_copy;
  static const seat = Iconsax.element_4_copy;
  static const passenger = Iconsax.profile_2user_copy;
  static const chevronDown = Iconsax.arrow_down_1_copy;
  static const luggage = Iconsax.bag_2_copy;
  static const download = Iconsax.import_1_copy;
  static const location = Iconsax.location_copy;
  static const gps = Iconsax.gps_copy;
  static const chevronRight = Iconsax.arrow_right_3_copy;
  static const check = Iconsax.tick_circle;
  static const crown = Iconsax.crown_1;
  static const wallet = Iconsax.wallet_2_copy;
  static const shield = Iconsax.shield_tick_copy;
  static const settings = Iconsax.setting_2_copy;
  static const help = Iconsax.message_question_copy;
  static const logout = Iconsax.logout_copy;
  static const star = Iconsax.star_1_copy;
  static const flash = Iconsax.flash_1;
  static const scan = Iconsax.scan_barcode_copy;
  static const scanFrame = Iconsax.scan;
  static const share = Iconsax.share_copy;

  // Travel documents
  static const passport = Iconsax.personalcard_copy;
  static const visa = Iconsax.document_text_copy;
  static const briefcase = Iconsax.briefcase_copy;
  static const car = Iconsax.car_copy;

  // Documents & uploads
  static const document = Iconsax.document_copy;
  static const documentUpload = Iconsax.document_upload_copy;
  static const upload = Iconsax.export_copy;
  static const gallery = Iconsax.gallery_copy;
  static const camera = Iconsax.camera_copy;
  static const clipboard = Iconsax.clipboard_text_copy;
  static const task = Iconsax.task_square_copy;
  static const calendarTick = Iconsax.calendar_tick_copy;
  static const verify = Iconsax.verify_copy;

  // Money & reporting
  static const receipt = Iconsax.receipt_2_copy;
  static const receiptText = Iconsax.receipt_text_copy;
  static const chart = Iconsax.chart_2_copy;
  static const graph = Iconsax.graph_copy;
  static const trendUp = Iconsax.trend_up_copy;
  static const trendDown = Iconsax.trend_down_copy;
  static const card = Iconsax.card_copy;
  static const money = Iconsax.money_copy;
  static const discount = Iconsax.discount_shape_copy;

  // People & contact
  static const people = Iconsax.people_copy;
  static const userAdd = Iconsax.user_add_copy;
  static const userTick = Iconsax.user_tick_copy;
  static const call = Iconsax.call_copy;
  static const message = Iconsax.message_text_copy;
  static const securityUser = Iconsax.security_user_copy;

  // Places & amenities
  static const map = Iconsax.map_copy;
  static const global = Iconsax.global_copy;
  static const flag = Iconsax.flag_copy;
  static const wifi = Iconsax.wifi_copy;
  static const coffee = Iconsax.coffee_copy;
  static const wind = Iconsax.wind_copy;
  static const sun = Iconsax.sun_1_copy;
  static const weight = Iconsax.weight_copy;
  static const gasStation = Iconsax.gas_station_copy;
  static const speedometer = Iconsax.speedometer_copy;
  static const heart = Iconsax.heart_copy;
  static const heartFilled = Iconsax.heart;
  static const starFilled = Iconsax.star_1;

  // Small controls
  static const add = Iconsax.add_copy;
  static const minus = Iconsax.minus_copy;
  static const close = Iconsax.close_circle_copy;
  static const info = Iconsax.info_circle_copy;
  static const warning = Iconsax.warning_2_copy;
  static const timer = Iconsax.timer_1_copy;
  static const edit = Iconsax.edit_2_copy;
  static const arrowRight = Iconsax.arrow_right_1_copy;

  // Auth
  static const user = Iconsax.user_copy;
  static const mail = Iconsax.sms_copy;
  static const lock = Iconsax.lock_1_copy;
  static const eye = Iconsax.eye_copy;
  static const eyeOff = Iconsax.eye_slash_copy;

  // Flight services
  static const flightTracking = Iconsax.radar_2_copy;
  static const checkIn = Iconsax.login_copy;
  static const biometrics = Iconsax.finger_scan_copy;
  static const support = Iconsax.headphone_copy;
  static const insurance = Iconsax.health_copy;
  static const language = Iconsax.language_circle_copy;
  static const sort = Iconsax.sort_copy;
  static const protection = Iconsax.security_safe_copy;
  static const night = Iconsax.moon_copy;
  static const meal = Iconsax.coffee_copy;

  // My Flights & trip management
  static const copyText = Iconsax.copy_copy;
  static const calendarAdd = Iconsax.calendar_add_copy;
  static const ticketDownload = Iconsax.document_download_copy;
  static const walletAdd = Iconsax.wallet_add_1_copy;
  static const ticket = Iconsax.ticket_copy;
  static const ticketCancelled = Iconsax.ticket_expired_copy;
  static const bookAgain = Iconsax.refresh_copy;
  static const cancelBooking = Iconsax.close_square_copy;
  static const refund = Iconsax.money_recive_copy;
  static const route = Iconsax.routing_2_copy;
  static const travelDocument = Iconsax.security_card_copy;
  static const bagAdded = Iconsax.bag_tick_copy;
  static const powerBank = Iconsax.battery_charging_copy;
  static const flammable = Iconsax.danger_copy;
  static const explosive = Iconsax.flash_circle_copy;
  static const toxic = Iconsax.shield_cross_copy;
  static const sharp = Iconsax.scissor_copy;

  // Profile & account
  static const trashBin = Iconsax.trash_copy;
  static const devicePhone = Iconsax.mobile_copy;
  static const deviceDesktop = Iconsax.monitor_copy;
  static const passwordKey = Iconsax.key_copy;
  static const passwordCheck = Iconsax.password_check_copy;
  static const rewardGift = Iconsax.gift_copy;
  static const rewardMedal = Iconsax.medal_star_copy;
  static const rewardCup = Iconsax.cup_copy;
  static const liveChat = Iconsax.messages_2_copy;
  static const birthday = Iconsax.cake_copy;
  static const currencyCircle = Iconsax.dollar_circle_copy;
  static const dataExport = Iconsax.document_download_copy;
  static const deleteAccount = Iconsax.profile_delete_copy;
  static const savedCards = Iconsax.cards_copy;
  static const termsBook = Iconsax.book_1_copy;
  static const cardAdd = Iconsax.card_add_copy;
  static const cardDefault = Iconsax.card_tick_copy;
  static const helpBuoy = Iconsax.lifebuoy_copy;
  static const earnTicket = Iconsax.ticket_star_copy;
  static const rateLike = Iconsax.like_1_copy;
  static const translate = Iconsax.translate_copy;
  static const profileEdit = Iconsax.user_edit_copy;
  static const milesCoin = Iconsax.coin_copy;
  static const photoRemove = Iconsax.gallery_remove_copy;
  static const passportCard = Iconsax.personalcard_copy;
  static const travellerTick = Iconsax.profile_tick_copy;
  static const ratingStar = Iconsax.star_copy;
  static const ratingStarFilled = Iconsax.star;

  // Booking flow — fares, travellers, seats and payment. Payment methods
  // show their real logos (PaymentLogo), not icons.
  static const dayMorning = Iconsax.sun_fog_copy;
  static const dayEvening = Iconsax.cloud_sunny_copy;
  static const tickBox = Iconsax.tick_square;
  static const resetFilters = Iconsax.rotate_left_copy;
  static const fareChanges = Iconsax.repeat_copy;
  static const cabinBag = Iconsax.bag_happy_copy;
  static const notIncluded = Iconsax.minus_cirlce_copy;
  static const promoCode = Iconsax.ticket_discount_copy;
  static const autoSeat = Iconsax.magicpen_copy;
  static const travellerAdd = Iconsax.profile_add_copy;

  // Flight status & notifications
  static const gate = Iconsax.signpost_copy;
  static const terminal = Iconsax.building_3_copy;
  static const boardingAlarm = Iconsax.alarm_copy;
  static const bellRing = Iconsax.notification_bing_copy;
  static const statusSearch = Iconsax.search_status_copy;
  static const gateAssigned = Iconsax.location_tick_copy;
  static const arrowSwapHorizontal = Iconsax.arrow_swap_horizontal_copy;

  // The QR scanner
  static const torchOn = Iconsax.flash_1;
  static const torchOff = Iconsax.flash_slash_copy;
  static const keyboard = Iconsax.keyboard_copy;
  static const cameraOff = Iconsax.camera_slash_copy;
  static const link = Iconsax.link_21_copy;
}
