//go:build android

#include <jni.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>

#include "_cgo_export.h"

static JavaVM *g_vm = NULL;
static jobject g_vpn_service = NULL;
static jmethodID g_protect_mid = NULL;
static pthread_mutex_t g_protect_mu = PTHREAD_MUTEX_INITIALIZER;

JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM *vm, void *reserved) {
    (void)reserved;
    g_vm = vm;
    return JNI_VERSION_1_6;
}

int meho_android_protect_fd(int fd) {
    pthread_mutex_lock(&g_protect_mu);
    JavaVM *vm = g_vm;
    jobject svc = g_vpn_service;
    jmethodID mid = g_protect_mid;
    if (vm == NULL || svc == NULL || mid == NULL) {
        pthread_mutex_unlock(&g_protect_mu);
        return 1;
    }

    JNIEnv *env = NULL;
    int attached = 0;
    jint env_res = (*vm)->GetEnv(vm, (void **)&env, JNI_VERSION_1_6);
    if (env_res == JNI_EDETACHED) {
        if ((*vm)->AttachCurrentThread(vm, &env, NULL) != JNI_OK || env == NULL) {
            pthread_mutex_unlock(&g_protect_mu);
            return 0;
        }
        attached = 1;
    } else if (env_res != JNI_OK || env == NULL) {
        pthread_mutex_unlock(&g_protect_mu);
        return 0;
    }

    jboolean ok = (*env)->CallBooleanMethod(env, svc, mid, (jint)fd);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        ok = JNI_FALSE;
    }

    if (attached) {
        (*vm)->DetachCurrentThread(vm);
    }
    pthread_mutex_unlock(&g_protect_mu);
    return ok == JNI_TRUE ? 1 : 0;
}

static jstring cstring_to_jstring_and_free(JNIEnv *env, char *ptr) {
    if (ptr == NULL) {
        return (*env)->NewStringUTF(env, "{\"ok\":false,\"error\":\"null native response\"}");
    }
    jstring out = (*env)->NewStringUTF(env, ptr);
    meho_free_string(ptr);
    return out;
}

JNIEXPORT void JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeBindVpnService(
    JNIEnv *env,
    jobject thiz,
    jobject vpnService
) {
    (void)thiz;
    pthread_mutex_lock(&g_protect_mu);
    if (g_vpn_service != NULL) {
        (*env)->DeleteGlobalRef(env, g_vpn_service);
        g_vpn_service = NULL;
        g_protect_mid = NULL;
    }
    if (vpnService != NULL) {
        jclass cls = (*env)->GetObjectClass(env, vpnService);
        if (cls != NULL) {
            jmethodID mid = (*env)->GetMethodID(env, cls, "protect", "(I)Z");
            if ((*env)->ExceptionCheck(env)) {
                (*env)->ExceptionClear(env);
                mid = NULL;
            }
            (*env)->DeleteLocalRef(env, cls);
            if (mid != NULL) {
                g_vpn_service = (*env)->NewGlobalRef(env, vpnService);
                g_protect_mid = mid;
            }
        }
    }
    pthread_mutex_unlock(&g_protect_mu);
}

JNIEXPORT void JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeUnbindVpnService(
    JNIEnv *env,
    jobject thiz
) {
    (void)thiz;
    pthread_mutex_lock(&g_protect_mu);
    if (g_vpn_service != NULL) {
        (*env)->DeleteGlobalRef(env, g_vpn_service);
        g_vpn_service = NULL;
        g_protect_mid = NULL;
    }
    pthread_mutex_unlock(&g_protect_mu);
}

JNIEXPORT jstring JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeVersion(
    JNIEnv *env,
    jobject thiz
) {
    (void)thiz;
    return cstring_to_jstring_and_free(env, meho_version());
}

JNIEXPORT jstring JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeExtractTunSettings(
    JNIEnv *env,
    jobject thiz,
    jstring yamlText
) {
    (void)thiz;
    const char *yaml = yamlText ? (*env)->GetStringUTFChars(env, yamlText, NULL) : "";
    char *res = meho_extract_tun_settings((char *)yaml);
    if (yamlText && yaml) {
        (*env)->ReleaseStringUTFChars(env, yamlText, yaml);
    }
    return cstring_to_jstring_and_free(env, res);
}

JNIEXPORT jstring JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeExtractTunSettingsEx(
    JNIEnv *env,
    jobject thiz,
    jstring yamlText,
    jboolean proxyEnabled,
    jboolean tailnetEnabled
) {
    (void)thiz;
    const char *yaml = yamlText ? (*env)->GetStringUTFChars(env, yamlText, NULL) : "";
    char *res = meho_extract_tun_settings_ex((char *)yaml, proxyEnabled ? 1 : 0, tailnetEnabled ? 1 : 0);
    if (yamlText && yaml) {
        (*env)->ReleaseStringUTFChars(env, yamlText, yaml);
    }
    return cstring_to_jstring_and_free(env, res);
}

JNIEXPORT jstring JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeStart(
    JNIEnv *env,
    jobject thiz,
    jstring homeDir,
    jstring yamlText,
    jint tunFd,
    jint mtu,
    jlong memLimitBytes
) {
    (void)thiz;
    const char *home = homeDir ? (*env)->GetStringUTFChars(env, homeDir, NULL) : "";
    const char *yaml = yamlText ? (*env)->GetStringUTFChars(env, yamlText, NULL) : "";
    char *res = meho_start((char *)home, (char *)yaml, (int32_t)tunFd, (int32_t)mtu, (int64_t)memLimitBytes);
    if (homeDir && home) {
        (*env)->ReleaseStringUTFChars(env, homeDir, home);
    }
    if (yamlText && yaml) {
        (*env)->ReleaseStringUTFChars(env, yamlText, yaml);
    }
    return cstring_to_jstring_and_free(env, res);
}

JNIEXPORT jstring JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeStartEx(
    JNIEnv *env,
    jobject thiz,
    jstring homeDir,
    jstring yamlText,
    jint tunFd,
    jint mtu,
    jlong memLimitBytes,
    jboolean proxyEnabled,
    jboolean tailnetEnabled
) {
    (void)thiz;
    const char *home = homeDir ? (*env)->GetStringUTFChars(env, homeDir, NULL) : "";
    const char *yaml = yamlText ? (*env)->GetStringUTFChars(env, yamlText, NULL) : "";
    char *res = meho_start_ex(
        (char *)home,
        (char *)yaml,
        (int32_t)tunFd,
        (int32_t)mtu,
        (int64_t)memLimitBytes,
        proxyEnabled ? 1 : 0,
        tailnetEnabled ? 1 : 0
    );
    if (homeDir && home) {
        (*env)->ReleaseStringUTFChars(env, homeDir, home);
    }
    if (yamlText && yaml) {
        (*env)->ReleaseStringUTFChars(env, yamlText, yaml);
    }
    return cstring_to_jstring_and_free(env, res);
}

JNIEXPORT jstring JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeReload(
    JNIEnv *env,
    jobject thiz,
    jstring yamlText
) {
    (void)thiz;
    const char *yaml = yamlText ? (*env)->GetStringUTFChars(env, yamlText, NULL) : "";
    char *res = meho_reload((char *)yaml);
    if (yamlText && yaml) {
        (*env)->ReleaseStringUTFChars(env, yamlText, yaml);
    }
    return cstring_to_jstring_and_free(env, res);
}

JNIEXPORT jstring JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeReloadEx(
    JNIEnv *env,
    jobject thiz,
    jstring yamlText,
    jboolean proxyEnabled,
    jboolean tailnetEnabled
) {
    (void)thiz;
    const char *yaml = yamlText ? (*env)->GetStringUTFChars(env, yamlText, NULL) : "";
    char *res = meho_reload_ex((char *)yaml, proxyEnabled ? 1 : 0, tailnetEnabled ? 1 : 0);
    if (yamlText && yaml) {
        (*env)->ReleaseStringUTFChars(env, yamlText, yaml);
    }
    return cstring_to_jstring_and_free(env, res);
}

JNIEXPORT void JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeStop(
    JNIEnv *env,
    jobject thiz
) {
    (void)env;
    (void)thiz;
    meho_stop();
}

JNIEXPORT void JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeNotifyNetworkChange(
    JNIEnv *env,
    jobject thiz
) {
    (void)env;
    (void)thiz;
    meho_notify_network_change();
}

JNIEXPORT jstring JNICALL
Java_com_keithxc_meho_core_MehoCoreBridge_nativeHandleIpc(
    JNIEnv *env,
    jobject thiz,
    jstring requestJson
) {
    (void)thiz;
    const char *req = requestJson ? (*env)->GetStringUTFChars(env, requestJson, NULL) : "{}";
    char *res = meho_handle_ipc((char *)req);
    if (requestJson && req) {
        (*env)->ReleaseStringUTFChars(env, requestJson, req);
    }
    return cstring_to_jstring_and_free(env, res);
}
