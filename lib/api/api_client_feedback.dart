part of 'api_client.dart';

extension ApiClientFeedbackX on ApiClient {
  void showDialog(String title, String content) {
    showAppSnackbar(title, content);
  }

  void showNetErrSnackBar() {
    showAppSnackbar(
      I18n.networkError.tr,
      I18n.networkConnectTimeout.tr,
      duration: const Duration(seconds: 5),
      isError: true,
    );
  }

  void showNetErrCodeSnackBar(String msg, int code) {
    showAppSnackbar(
      I18n.networkError.tr,
      '${I18n.networkErrorCode.tr}: $code | $msg',
      duration: const Duration(seconds: 5),
      isError: true,
    );
  }
}
