import 'package:dio/dio.dart';

class DioClient {
  static Dio get instance {
    final dio = Dio(
      BaseOptions(
        baseUrl: 'https://api.yourdomain.com/v1/', // Update with base backend API domain
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          // Attach Authorization Bearer Tokens here if necessary
          return handler.next(options);
        },
        onError: (DioException e, handler) {
          // Centralized error logging and standard handler logic
          return handler.next(e);
        },
      ),
    );

    return dio;
  }
}
