/// Every word the Easy Requests look shows (spec §6, §7): English only, the
/// spec's words verbatim. Each task adds its own section below; keep one
/// section per screen or topic so additions never touch another's words.
library;

// ---- Card pills (§6.1) ----
const easyPillProblem = 'Problem';
const easyPillNotSaved = 'Not saved';
const easyPillOfficeChecking = 'Office checking';
const easyPillDraft = 'Draft';
const easyPillWaiting = 'Waiting';
const easyPillCancelled = 'Cancelled';
const easyPillReceived = 'Received';
const easyPillArranging = 'Arranging';
const easyPillArranged = 'Arranged';

// ---- Card status lines (§6.1) ----
const easyLineRefused = 'The office could not take it. Tap to fix.';
const easyLineNotSaved = 'A change was not saved. Tap to see why.';
const easyLineSorting = 'The office is sorting it out';
const easyLineDraft = 'Not sent yet · tap to finish';
const easyLineWaitingSignal = 'Waiting for signal. It sends by itself.';
const easyLineCancelled = 'This request was cancelled.';
const easyLineGotIt = 'The office got it';
const easyLineAllArranged = 'All items arranged';
String easyLineSomeArranged(int a, int n) => '$a of $n items arranged';

// ---- Card chip (§6.1, C18, P5) ----
String easyChipHeld(int count, String scope) =>
    count == 1 ? '1 item waits for $scope to start' : '$count items wait for $scope to start';
const easyDifferingScopes = 'their part of the work';
String easyChipDelivery(String day) => 'Expected delivery $day';

// ---- Tracking status card (§6.7) ----
const easyStatusProblemTitle = 'There is a problem';
const easyStatusNotSavedTitle = 'Something was not saved';
const easyStatusSortingTitle = 'The office is sorting it out';
const easyStatusSortingBody = "You don't need to do anything.";
const easyStatusWaitingTitle = 'Waiting for signal';
const easyStatusWaitingBody = "It sends by itself when there is signal. You don't need to do anything.";
const easyStatusCancelledTitle = 'Cancelled';
const easyStatusCancelledBody = 'This request was cancelled.';
const easyStatusHoldTitle = 'On hold';
String easyStatusHoldBody(String scope) => "The office buys these when $scope starts. You don't need to send it again.";
const easyStatusGotItTitle = 'The office got it';
const easyStatusBeingArrangedTitle = 'Being arranged';
const easyStatusAllArrangedTitle = 'All arranged';
String easyStatusExpected(String day) => 'Expected delivery: $day';
const easyStatusWillArrange = 'They will arrange your items.';
const easyStatusAllArrangedNoDate = 'Your items are arranged.';

// ---- Tracker (§6.7, C17) ----
const easyStepSaved = 'Saved on this phone';
const easyStepSent = 'Sent';
const easyStepSentWhenSignal = 'When there is signal';
const easyStepGotIt = 'The office got it';
const easyStepArranging = 'Being arranged';
String easyStepArrangedSub(int a, int n) => '$a of $n items arranged';
const easyStepDelivery = 'Delivery';
String easyStepExpected(String day) => 'Expected $day';

// ---- Item pills (§6.7) ----
const easyItemSorting = 'The office is sorting it out';
const easyItemCancelled = 'Cancelled';
const easyItemRemoved = 'Removed';
String easyItemChanging(String amount) => 'Changing to $amount · waiting for signal';
const easyItemChecking = 'The office is checking your change';
String easyItemHeld(String scope) => 'On hold until $scope starts';
String easyItemArranged(String day) => 'Arranged · expected $day';
const easyItemPartly = 'Partly arranged';
const easyItemFromStock = 'From stock';
const easyItemWaiting = 'Waiting for the office';
const easyItemUrgentSuffix = ' · Urgent';

// ---- Urgent days (Needed by) ----
const easyUrgentToday = 'Today';
const easyUrgentTomorrow = 'Tomorrow';
/// Monday first, as DateTime.weekday counts.
const easyWeekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

// ---- Item list (§6.3) ----
const easySearchHint = 'Type what you need';
const easyAllTypes = 'All types';
const easyResults = 'Results';
const easyEverything = 'Everything';
const easyAddItem = '+ Add';
const easyEditItem = 'Edit';
const easyPickItem = 'Pick';
const easyPickTitle = 'Pick the new item';
const easyToolSuffix = ' · Tool';
String easyInBasket(String amount, String unit) => 'In your basket: $amount $unit';
const easyNothingFound = 'Nothing in the list has that name.';
const easyCantFindWriteIt = "Can't find it? · Write it";

// ---- Basket bar (§6.1, §6.3) ----
String easyBasketCount(int n) => n == 1 ? '1 item in your basket' : '$n items in your basket';
const easyView = 'View';

// ---- Item sheet (§6.5) ----
const easyNotInList = 'Not in the list';
const easyHowMany = 'How many?';
const easyWhenNeeded = 'When do you need it?';
const easyNormal = 'Normal';
const easyUrgent = 'Urgent';
const easyWhyUrgent = 'Why is it urgent?';
const easyNeededBy = 'Needed by';
const easyOtherDay = 'Other day';
const easyWhichPart = 'Which part of the work?';
const easyNotSure = 'Not sure? Leave it. The office picks.';
const easyWhoIsItFor = 'Who in the team is it for?';
const easyTheTeam = 'The team';
const easyAddPhoto = 'Add photo';
const easyRemovePhoto = 'Remove';
const easyAddNote = 'Add note';
const easyNoteLabel = 'Note';
const easyPhotoNotKept = 'The photo was not saved. Try again.';
const easyNotSaved = 'This phone could not save it. Try again.';
const easyMissingAmount = 'Enter how many.';
const easyMissingReason = 'Say why it is urgent, or choose Normal.';
const easyMissingDay = 'Pick the day you need it.';
const easyAddToBasket = 'Add to basket';
String easyAddToBasketWith(String amount, String unit) => 'Add to basket · $amount $unit';
const easySave = 'Save';
String easyIsInBasket(String name) => '$name is in your basket.';
const easyChangeItem = 'Change the item';
const easyAddAgain = 'Add it again as another item';
const easyRemove = 'Remove';
const easyRemoveTitle = 'Remove this item?';
const easyRemoveBody = 'Its photos are deleted from this phone.';
const easyKeep = 'Keep';
String easyRemoved(String name) => 'Removed $name.';
const easyUndo = 'Undo';

// ---- Write it (§6.3, C3) ----
const easyWriteTitle = 'Write the item';
const easyWriteSub = 'The office will find it for you.';
const easyWhatIsIt = 'What is it?';
const easyMaterialOrTool = 'Is it a material or a tool?';
const easyMaterial = 'Material';
const easyTool = 'Tool';
const easyCountedIn = 'Counted in';
const easyUnitChips = ['pc', 'bag', 'box', 'kg', 'm', 'set', 'can', 'L'];
const easyUnitOther = 'Other';
const easyUnitOtherHint = 'Type the unit';
const easyWriteNext = 'Next: how many';
const easyWriteSave = 'Save the item';
const easyMissingName = 'Write what the item is.';
const easyMissingUnit = 'Pick how it is counted.';

// ---- Deliver to (§6.4) ----
const easyDeliverTitle = 'Deliver to';
const easyWhoForTitle = 'Who is it for?';
const easyJustMe = 'Just me';
const easyWhichProject = 'Which project?';
const easyAdditionalWorks = ' · Additional works';
const easyTimedInHere = 'You timed in here today';
const easyDone = 'Done';
String easyWillClear(String items) => 'Some choices on your items will be cleared: $items.';
const easyChangeIt = 'Change it';
const easyKeepIt = 'Keep it';
const easyLess = 'Less';
const easyMore = 'More';

// ---- Item list: back button (Task 10 fix round 1) ----
const easyBack = 'Back';

// ---- Basket (§6.6) ----
const easyBasketTitle = 'Your basket';
const easyBasketEmpty = 'Nothing in your basket yet.';
const easyChoosePlace = 'Choose a project';
const easyWhereShouldItGo = 'Where should it go?';
const easyChange = 'Change';
String easyTagUrgent(String? day) => day == null ? 'URGENT' : 'URGENT · by $day';
String easyTagPhotos(int n) => n == 1 ? '1 photo' : '$n photos';
const easyTagNote = 'Note';
const easyNoLongerInList = 'No longer in the list';
const easyAddMoreItems = 'Add more items';
const easyAddNoteForOffice = 'Add a note for the office';
const easySendToOffice = 'Send to the office';
const easySaveForLater = 'Save for later';
const easySavedForLater = "Saved for later. You'll find it in My requests.";
const easyEmptyBasket = 'Empty the basket';
const easyEmptyTitle = 'Empty the basket?';
const easyEmptyBody = 'Everything in it is removed from this phone, photos too.';
const easyEmptyIt = 'Empty it';
const easySayAddFirst = 'Add something to the basket first.';
const easySayChoosePlace = 'Choose where it goes.';
const easySayHowMany = 'Enter how many for each item.';
const easyEarlierKept = 'Your earlier basket is kept in My requests.';

// ---- Sent screen (§6.6, P8) ----
const easySentTitle = 'Sent to the office!';
const easySentBody = 'The office got your request. You can follow it in My requests.';
const easySendingTitle = 'Sending to the office';
const easySendingBody = 'Checking that the office got it.';
const easyQueuedTitle = 'Saved on this phone';
const easyQueuedBody = 'No signal right now. It sends by itself when there is signal.';
const easySeeMyRequest = 'See my request';
const easyBackToHome = 'Back to home';

// ---- My request (§6.7) ----
const easyMyRequest = 'My request';
String easyTeamRequest(String name) => "$name's request";
const easyTrackGone = 'This request is no longer on the list.';
const easyFixIt = 'Fix it';
const easyOk = 'OK';
const easyFixRefused = "This request can't be changed now. Pull down to refresh.";
const easyItemsHeading = 'Items';
const easyStillNeed = 'How many do you still need?';
const easyOfficeSorts = 'If the office already bought some, they will sort it out.';
const easyDontNeed = "I don't need it anymore";
String easyRemoveFromRequest(String name) => 'Remove $name from the request?';
const easyYesRemove = 'Yes, remove it';
const easyYourNote = 'Your note';
const easyCancelWhole = 'Cancel the whole request';
const easyCancelWholeTitle = 'Cancel the whole request?';
const easyCancelWholeBody = 'Every item still open is cancelled. The office is told.';
const easyCancelTheRequest = 'Cancel the request';

// ---- Easy home (§6.1) ----
const easySearchBarHint = 'Search boards, hinges, lights…';
String easyNoSignalSaved(String day, String time) => 'No signal. Showing what this phone saved on $day, $time.';
String easyRedCardTitle(int n) => n == 1 ? '1 request needs you' : '$n requests need you';
const easyTapToSee = 'Tap here to see';
const easyWhatDoYouNeed = 'What do you need?';
const easyAskAgainTitle = 'Things you asked for before';
String easyLastTime(String amount, String unit) => 'Last time: $amount $unit';
const easySeeAll = 'See all';
const easyHomeTitle = 'Requests';
const easyHomeSub = 'Materials and tools for your projects.';
const easyMyRequestsTitle = 'My requests';
const easyFilterAll = 'All';
const easyFilterNotSent = 'Not sent';
const easyFilterSent = 'Sent';
const easyFilterCancelled = 'Cancelled';
const easyFilterNone = 'No requests here.';
const easyNothingYet = 'Nothing here yet. Tap a type or search to ask for materials or tools.';
String easyItemCount(int n) => n == 1 ? '1 item' : '$n items';

// ---- Type tiles (§6.2, F10) ----
const easyToolsTile = 'Tools';
const easyMoreTypes = 'More types';
const easyFewerTypes = 'Fewer types';
