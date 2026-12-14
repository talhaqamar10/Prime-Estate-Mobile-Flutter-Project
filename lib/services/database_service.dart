import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../models/property_model.dart';

typedef InquiryItem = Map<String, dynamic>;

class DatabaseService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  static const String merchantTitle = 'Prime Estate Official Merchant';
  static const String merchantEasyPaisa = '0327-9659062 (EasyPaisa / JazzCash)';
  static const String merchantBankIban = 'PK36MEZN0001234567890123 (Meezan Bank)';

  static const String cloudinaryCloudName = 'ucmjfxwv';
  static const String cloudinaryUploadPreset = 'prime_unsigned';

  static Future<String> uploadToCloudinary({
    required String localPath,
    required bool isVideo,
  }) async {
    final file = File(localPath);
    if (!file.existsSync()) return localPath;

    final resourceType = isVideo ? 'video' : 'image';
    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudinaryCloudName/$resourceType/upload',
    );

    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = cloudinaryUploadPreset
      ..files.add(await http.MultipartFile.fromPath('file', file.path));

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);

    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return '${data['secure_url'] ?? localPath}';
    }
    return localPath;
  }

  static String _currentMonthKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  static Future<UserAccount?> getCurrentUser() async {
    final fbUser = _auth.currentUser;
    if (fbUser == null) return null;

    final docRef = _db.collection('users').doc(fbUser.uid);
    final snap = await docRef.get();
    final monthKey = _currentMonthKey();

    if (!snap.exists) {
      final email = fbUser.email ?? '';
      final isAdmin = email.toLowerCase() == 'admin@primeestate.pk';
      final fresh = UserAccount(
        uid: fbUser.uid,
        fullName: fbUser.displayName ?? (isAdmin ? 'Admin' : 'Prime User'),
        username: email,
        phone: '',
        isAdmin: isAdmin,
        accountType: 'individual',
        currentMonthKey: monthKey,
        freePostsUsedThisMonth: 0,
        activePackage: 'none',
        packagePostsRemaining: 0,
        createdAt: DateTime.now().toIso8601String(),
      );
      await docRef.set(fresh.toJson());
      return fresh;
    }

    var account = UserAccount.fromJson(snap.data()!, docId: snap.id);

    if (account.currentMonthKey != monthKey) {
      await docRef.update({
        'currentMonthKey': monthKey,
        'freePostsUsedThisMonth': 0,
      });
      account = UserAccount(
        uid: account.uid,
        fullName: account.fullName,
        username: account.username,
        phone: account.phone,
        isAdmin: account.isAdmin,
        accountType: account.accountType,
        currentMonthKey: monthKey,
        freePostsUsedThisMonth: 0,
        activePackage: account.activePackage,
        packagePostsRemaining: account.packagePostsRemaining,
        savedMaskedPayment: account.savedMaskedPayment,
        createdAt: account.createdAt,
      );
    }

    return account;
  }

  static Future<void> logout() async {
    await _auth.signOut();
  }

  static Future<String?> login(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );
      await getCurrentUser();
      return null;
    } on FirebaseAuthException catch (e) {
      return e.message ?? 'Login failed. Check your email and password.';
    } catch (e) {
      return 'Login error: $e';
    }
  }

  static Future<String?> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    required String accountType,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );
      final uid = cred.user!.uid;
      await cred.user!.updateDisplayName(fullName.trim());

      final cleanEmail = email.trim().toLowerCase();
      final isAdmin = cleanEmail == 'admin@primeestate.pk';

      final newUser = UserAccount(
        uid: uid,
        fullName: fullName.trim(),
        username: email.trim(),
        phone: phone.trim(),
        isAdmin: isAdmin,
        accountType: accountType,
        currentMonthKey: _currentMonthKey(),
        freePostsUsedThisMonth: 0,
        activePackage: 'none',
        packagePostsRemaining: 0,
        createdAt: DateTime.now().toIso8601String(),
      );

      await _db.collection('users').doc(uid).set(newUser.toJson());
      return null;
    } on FirebaseAuthException catch (e) {
      return e.message ?? 'Registration failed.';
    } catch (e) {
      return 'Registration error: $e';
    }
  }

  static String maskAccountIdentifier(String method, String rawNumber) {
    final digits = rawNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 4) return '$method ••••';
    final last4 = digits.substring(digits.length - 4);
    if (method == 'Card') {
      return 'Card **** **** **** $last4';
    }
    return '$method *******$last4';
  }

  static Future<void> processSecurePackagePayment({
    required UserAccount user,
    required PackagePlan plan,
    required String paymentMethod,
    required String accountOrCardNumber,
    required String accountHolderName,
  }) async {
    final masked = maskAccountIdentifier(paymentMethod, accountOrCardNumber);

    await _secureStorage.write(
      key: 'last_payment_method_${user.uid}',
      value: masked,
    );

    await _db.collection('payment_transactions').add({
      'userUid': user.uid,
      'userName': user.fullName,
      'userEmail': user.username,
      'planId': plan.id,
      'planName': plan.name,
      'postsAdded': plan.postLimit,
      'amountPkr': plan.pricePkr,
      'paymentMethod': paymentMethod,
      'maskedSenderAccount': masked,
      'senderHolderName': accountHolderName.trim(),
      'merchantDestination': paymentMethod == 'Card' ? merchantBankIban : merchantEasyPaisa,
      'status': 'COMPLETED',
      'paidAt': DateTime.now().toIso8601String(),
    });

    await _db.collection('users').doc(user.uid).update({
      'activePackage': plan.id,
      'packagePostsRemaining': FieldValue.increment(plan.postLimit),
      'savedMaskedPayment': masked,
    });
  }

  static Future<void> consumeUserQuota({
    required String uid,
    required bool usePackage,
  }) async {
    if (usePackage) {
      final snap = await _db.collection('users').doc(uid).get();
      final rem = int.tryParse('${snap.data()?['packagePostsRemaining'] ?? 0}') ?? 0;
      final nextRem = (rem - 1) < 0 ? 0 : (rem - 1);
      await _db.collection('users').doc(uid).update({
        'packagePostsRemaining': nextRem,
        if (nextRem == 0) 'activePackage': 'none',
      });
    } else {
      await _db.collection('users').doc(uid).update({
        'currentMonthKey': _currentMonthKey(),
        'freePostsUsedThisMonth': FieldValue.increment(1),
      });
    }
  }

  static Future<List<UserAccount>> fetchAllUsers() async {
    final snap = await _db.collection('users').get();
    final users = snap.docs
        .map((d) => UserAccount.fromJson(d.data(), docId: d.id))
        .toList();
    users.sort((a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
    return users;
  }

  static Future<void> adminUpdateUser(UserAccount user) async {
    await _db.collection('users').doc(user.uid).update(user.toJson());
  }

  static Future<void> adminDeleteUser(String uid) async {
    await _db.collection('users').doc(uid).delete();
  }

  static Future<List<PropertyListing>> fetchProperties() async {
    final snap = await _db.collection('properties').get();
    final props = snap.docs
        .map((d) => PropertyListing.fromJson(d.data(), documentId: d.id))
        .toList();
    return _sortByPackagePriority(props);
  }

  static Future<List<PropertyListing>> fetchUserProperties(String uid) async {
    final snap = await _db
        .collection('properties')
        .where('ownerUid', isEqualTo: uid)
        .get();
    final props = snap.docs
        .map((d) => PropertyListing.fromJson(d.data(), documentId: d.id))
        .toList();
    props.sort((a, b) => (b.id ?? 0).compareTo(a.id ?? 0));
    return props;
  }

  static List<PropertyListing> _sortByPackagePriority(List<PropertyListing> list) {
    list.sort((a, b) {
      final rankDiff = b.tierRank.compareTo(a.tierRank);
      if (rankDiff != 0) return rankDiff;
      return (b.id ?? 0).compareTo(a.id ?? 0);
    });
    return list;
  }

  static Future<bool> createProperty(PropertyListing prop) async {
    await _db.collection('properties').add(prop.toJson());
    return true;
  }

  static Future<void> updateProperty(PropertyListing prop) async {
    if (prop.docId != null && prop.docId!.isNotEmpty) {
      await _db.collection('properties').doc(prop.docId).update(prop.toJson());
    }
  }

  static Future<void> deleteProperty(PropertyListing prop) async {
    if (prop.docId != null && prop.docId!.isNotEmpty) {
      await _db.collection('properties').doc(prop.docId).delete();
    }
  }

  static Future<List<ChatMessage>> fetchThreadMessages({
    required String propertyDocId,
    required String buyerUid,
  }) async {
    final snap = await _db
        .collection('properties')
        .doc(propertyDocId)
        .collection('threads')
        .doc(buyerUid)
        .collection('messages')
        .orderBy('SentAt')
        .get();
    return snap.docs
        .map((d) => ChatMessage.fromJson(d.data(), documentId: d.id))
        .toList();
  }

  static Future<void> sendThreadMessage(ChatMessage msg) async {
    final threadRef = _db
        .collection('properties')
        .doc(msg.propertyDocId)
        .collection('threads')
        .doc(msg.buyerUid);

    await threadRef.set({
      'propertyDocId': msg.propertyDocId,
      'propertyTitle': msg.propertyTitle,
      'buyerUid': msg.buyerUid,
      'buyerName': msg.senderUid == msg.buyerUid ? msg.senderName : null,
      'sellerUid': msg.receiverUid == msg.buyerUid ? msg.senderUid : msg.receiverUid,
      'lastMessage': msg.messageText,
      'updatedAt': msg.sentAt,
    }, SetOptions(merge: true));

    await _db
        .collection('user_inquiries')
        .doc('${msg.propertyDocId}_${msg.buyerUid}')
        .set({
      'propertyDocId': msg.propertyDocId,
      'propertyTitle': msg.propertyTitle,
      'buyerUid': msg.buyerUid,
      'buyerName': msg.senderUid == msg.buyerUid ? msg.senderName : null,
      'sellerUid': msg.senderUid == msg.buyerUid ? msg.receiverUid : msg.senderUid,
      'lastMessage': msg.messageText,
      'updatedAt': msg.sentAt,
    }, SetOptions(merge: true));

    await threadRef.collection('messages').add(msg.toJson());
  }

  static Future<List<InquiryItem>> fetchSellerInquiries(String sellerUid) async {
    final snap = await _db
        .collection('user_inquiries')
        .where('sellerUid', isEqualTo: sellerUid)
        .get();
    final list = snap.docs.map((d) => <String, dynamic>{'id': d.id, ...d.data()}).toList();
    list.sort((a, b) => '${b['updatedAt'] ?? ''}'.compareTo('${a['updatedAt'] ?? ''}'));
    return list;
  }

  static List<MaterialRate> defaultRates() => [
        MaterialRate(rateKey: 'cement', materialName: 'Portland Cement (50kg Bag)', unitLabel: 'Bags', unitPricePkr: 1450, greyQtyPerSqFt: 0.42, furnishedQtyPerSqFt: 0.48),
        MaterialRate(rateKey: 'steel', materialName: 'Deformed Steel Bar (Saria)', unitLabel: 'Kg', unitPricePkr: 265, greyQtyPerSqFt: 3.80, furnishedQtyPerSqFt: 4.20),
        MaterialRate(rateKey: 'bricks', materialName: 'First-Class Awwal Bricks', unitLabel: 'Bricks', unitPricePkr: 18, greyQtyPerSqFt: 28.0, furnishedQtyPerSqFt: 30.0),
        MaterialRate(rateKey: 'sand', materialName: 'Lawrancepur / Chenab Sand', unitLabel: 'Cu.Ft', unitPricePkr: 85, greyQtyPerSqFt: 2.20, furnishedQtyPerSqFt: 2.60),
        MaterialRate(rateKey: 'crush', materialName: 'Margalla Crush (Bajri)', unitLabel: 'Cu.Ft', unitPricePkr: 145, greyQtyPerSqFt: 1.80, furnishedQtyPerSqFt: 2.00),
        MaterialRate(rateKey: 'tiles', materialName: 'Porcelain Floor & Bath Tiles', unitLabel: 'Sq.Ft', unitPricePkr: 290, greyQtyPerSqFt: 0.0, furnishedQtyPerSqFt: 1.15),
        MaterialRate(rateKey: 'wood', materialName: 'Solid Wood Doors & Wardrobes', unitLabel: 'Sq.Ft', unitPricePkr: 420, greyQtyPerSqFt: 0.0, furnishedQtyPerSqFt: 1.00),
        MaterialRate(rateKey: 'electrical', materialName: 'Copper Wiring, Breakers & Lights', unitLabel: 'Sq.Ft', unitPricePkr: 240, greyQtyPerSqFt: 0.35, furnishedQtyPerSqFt: 1.00),
        MaterialRate(rateKey: 'plumbing', materialName: 'UPVC Pipes, Sanitary & Fittings', unitLabel: 'Sq.Ft', unitPricePkr: 260, greyQtyPerSqFt: 0.40, furnishedQtyPerSqFt: 1.00),
        MaterialRate(rateKey: 'paint', materialName: 'Weather Shield & Interior Paint', unitLabel: 'Sq.Ft', unitPricePkr: 150, greyQtyPerSqFt: 0.0, furnishedQtyPerSqFt: 1.00),
        MaterialRate(rateKey: 'labor', materialName: 'Mason & Contractor Labor', unitLabel: 'Sq.Ft', unitPricePkr: 750, greyQtyPerSqFt: 1.00, furnishedQtyPerSqFt: 1.35),
      ];

  static Future<List<MaterialRate>> fetchMaterialRates() async {
    try {
      final snap = await _db.collection('material_rates').get();
      if (snap.docs.isNotEmpty) {
        return snap.docs.map((d) => MaterialRate.fromJson(d.data())).toList();
      }
      final defaults = defaultRates();
      for (final r in defaults) {
        await _db.collection('material_rates').doc(r.rateKey).set(r.toJson());
      }
      return defaults;
    } catch (_) {}
    return defaultRates();
  }

  static Future<void> saveOrAddMaterialRate(MaterialRate rate) async {
    await _db.collection('material_rates').doc(rate.rateKey).set(rate.toJson());
  }

  static Future<void> updateMaterialRate(String rateKey, double newPrice) async {
    await _db.collection('material_rates').doc(rateKey).update({'UnitPricePkr': newPrice});
  }
}