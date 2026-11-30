import '../../core/domain/tx_kind.dart';

/// Ảnh chụp những lựa chọn đang có trên màn ghi giao dịch, kèm mọi quy tắc:
/// công tắc nào được bật, đổi loại thì dọn trường nào, chọn còn thiếu gì, và
/// khi lưu thì gửi id nào xuống DB.
///
/// Không giữ trạng thái: màn hình vẫn sở hữu các trường và dựng một bản chụp
/// mỗi lần cần hỏi. Nhờ vậy quy tắc test được mà không cần dựng widget. Mọi
/// khác biệt giữa các loại giao dịch đều hỏi cờ của [TxKind], không so sánh
/// loại ở đây.
class TxForm {
  const TxForm({
    required this.kind,
    this.walletFromId,
    this.walletToId,
    this.categoryId,
    this.personId,
    this.fundId,
    this.paidByOther = false,
    this.receivableOnly = false,
    this.splitEnabled = false,
    this.billEnabled = false,
    this.isEditing = false,
  });

  final TxKind kind;
  final int? walletFromId;
  final int? walletToId;
  final int? categoryId;
  final int? personId;
  final int? fundId;

  /// Công tắc "người khác trả dùm" đang bật (có thể chưa được phép, xem
  /// [isPaidByOther]).
  final bool paidByOther;

  /// Chế độ "phải thu" không qua ví đang bật (có thể chưa được phép, xem
  /// [isReceivableOnly]).
  final bool receivableOnly;
  final bool splitEnabled;
  final bool billEnabled;
  final bool isEditing;

  /// Chỉ đổi các công tắc, giữ nguyên loại và các id.
  TxForm copyWithFlags({
    bool? paidByOther,
    bool? receivableOnly,
    bool? splitEnabled,
    bool? billEnabled,
    bool? isEditing,
  }) => TxForm(
    kind: kind,
    walletFromId: walletFromId,
    walletToId: walletToId,
    categoryId: categoryId,
    personId: personId,
    fundId: fundId,
    paidByOther: paidByOther ?? this.paidByOther,
    receivableOnly: receivableOnly ?? this.receivableOnly,
    splitEnabled: splitEnabled ?? this.splitEnabled,
    billEnabled: billEnabled ?? this.billEnabled,
    isEditing: isEditing ?? this.isEditing,
  );

  /// Có được chia tiền ở trạng thái hiện tại không. Trả dùm và hoá đơn chi
  /// tiết không đi cùng nhau: trả dùm tách hoá đơn thành nhiều giao dịch.
  /// Người khác trả thì mình chỉ ghi phần của mình, không có gì để chia. Sửa
  /// một giao dịch đã có thì không đụng tới cả nhóm.
  bool get canSplit =>
      !isEditing && kind.canSplit && !billEnabled && !isDebtOnlyMode;

  /// Đang ghi kiểu chia tiền.
  bool get usesSplit => canSplit && splitEnabled;

  bool get canPayByOther => kind.canBePaidByOther && !splitEnabled;

  /// Người khác trả dùm (Phải trả): không chọn ví, chọn người mình nợ.
  bool get isPaidByOther => canPayByOther && paidByOther;

  /// Phải thu không qua ví: không chọn ví, chọn người nợ mình.
  bool get isReceivableOnly => kind.canBeReceivableOnly && receivableOnly;

  /// Đang ở chế độ Ghi nợ không qua ví (Phải trả hoặc Phải thu).
  bool get isDebtOnlyMode => isPaidByOther || isReceivableOnly;

  /// Thanh chọn Phải trả / Phải thu ở đầu màn Ghi nợ.
  bool get showsDebtModeToggle => isDebtOnlyMode;

  bool get canBill => kind.canHaveBill && !splitEnabled;

  /// Đang dùng hoá đơn chi tiết: số tiền là tổng hoá đơn.
  bool get usesBill => canBill && billEnabled;

  /// Có lưu được các trường đang nhập thành mẫu chi tiêu không.
  bool get canSaveAsTemplate =>
      !isEditing &&
      kind.canSaveAsTemplate &&
      !splitEnabled &&
      !billEnabled &&
      !isDebtOnlyMode;

  /// Ô "Lấy từ quỹ": ghi nợ không qua ví thì tiền không qua quỹ nào của mình.
  bool get showsFundPicker => kind.canUseFund && !isDebtOnlyMode;

  /// Thanh chọn loại giao dịch: ẩn khi đang ở chế độ Ghi nợ không qua ví.
  bool get showsKindSelector => !isDebtOnlyMode;

  /// Ô chọn người: các loại nợ hoặc khoản chi do người khác trả dùm.
  bool get showsPersonPicker => kind.needsPerson || isPaidByOther;

  /// Tiêu đề thanh trên cùng của màn hình ghi/sửa giao dịch.
  String get title => isDebtOnlyMode
      ? 'Ghi nợ'
      : (isEditing ? 'Sửa giao dịch' : 'Ghi giao dịch');

  /// Đổi qua lại giữa Phải trả ([isPaidByOther]) và Phải thu
  /// ([isReceivableOnly]) trong chế độ Ghi nợ. Giữ lại người đã chọn và dọn
  /// các trường không liên quan. Đang sửa giao dịch thì không cho đổi.
  TxForm switchDebtMode({required bool receivable}) {
    if (isEditing) return this;
    return TxForm(
      kind: receivable ? TxKind.lend : TxKind.expense,
      personId: personId,
      paidByOther: !receivable,
      receivableOnly: receivable,
      isEditing: isEditing,
    );
  }

  /// Đổi loại giao dịch thì phải dọn những trường không còn ý nghĩa, nếu không
  /// sẽ ghi xuống DB một danh mục hoặc một người chẳng liên quan gì.
  ///
  /// Ví đang chọn được giữ lại khi đổi giữa các loại một chân ví, để đỡ phải
  /// chọn lại. Cùng loại thì trả về chính bản này.
  TxForm afterKindChange(TxKind next) {
    if (next == kind) return this;

    int? from;
    int? to;
    if (next.requiresBothWallets) {
      from = walletFromId ?? walletToId;
      to = null;
    } else {
      final currentWallet = kind.needsWalletFrom
          ? walletFromId
          : (kind.needsWalletTo ? walletToId : null);
      if (next.needsWalletFrom) {
        from = currentWallet;
      } else if (next.needsWalletTo) {
        to = currentWallet;
      }
    }

    return TxForm(
      kind: next,
      walletFromId: from,
      walletToId: to,
      categoryId: next.needsCategory ? categoryId : null,
      personId: next.needsPerson ? personId : null,
      // Chia tiền và lấy từ quỹ chỉ có nghĩa với loại cho phép.
      fundId: next.canUseFund ? fundId : null,
      splitEnabled: next.canSplit ? splitEnabled : false,
      paidByOther: next.canBePaidByOther ? paidByOther : false,
      receivableOnly: next.canBeReceivableOnly ? receivableOnly : false,
      billEnabled: billEnabled,
      isEditing: isEditing,
    );
  }

  /// Lý do chưa lưu được vì chọn thiếu, hoặc null nếu đủ.
  String? validateSelection() {
    if (kind.needsCategory && categoryId == null) {
      return 'Hãy chọn danh mục';
    }
    if (kind.needsPerson && personId == null) {
      return 'Hãy chọn người';
    }
    if (isPaidByOther) {
      return personId == null ? 'Hãy chọn người đã trả dùm' : null;
    }
    if (isReceivableOnly) {
      return null;
    }
    if (kind.requiresBothWallets) {
      if (walletFromId == null) return 'Hãy chọn ví nguồn';
      if (walletToId == null) return 'Hãy chọn ví nhận';
      // Nạp / rút quỹ ngay trong ví giữ quỹ thì hai chân trùng nhau là đúng.
      if (walletFromId == walletToId && fundId == null) {
        return 'Ví nguồn và ví nhận phải khác nhau';
      }
      return null;
    }
    if (kind.needsWalletFrom && walletFromId == null) {
      return 'Hãy chọn ví';
    }
    if (kind.needsWalletTo && walletToId == null) {
      return 'Hãy chọn ví';
    }
    return null;
  }

  // Ghi nợ không qua ví thì tiền không qua ví hay quỹ nào. Khoản chi thường
  // thì không mang người theo — có người là thành nợ.

  int? get walletFromIdToSave => isDebtOnlyMode ? null : walletFromId;

  int? get walletToIdToSave => isDebtOnlyMode ? null : walletToId;

  int? get fundIdToSave => isDebtOnlyMode ? null : fundId;

  int? get personIdToSave =>
      kind.needsPerson || isPaidByOther ? personId : null;
}
