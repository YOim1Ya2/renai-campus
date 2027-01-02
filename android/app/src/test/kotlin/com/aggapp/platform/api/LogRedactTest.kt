package com.aggapp.platform.api

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LogRedactTest {

    @Test
    fun redactsFullSemicolonDelimitedCookieChain() {
        val raw =
            "selectAccount done: uniqId=123 HTTP=200 " +
                "cookies=cna=aaa; cookie2=secret_c2; sgcookie=secret_sg; skt=secret_skt; _m_h5_tk=tok_123 status=ok"
        val redacted = LogRedact.redact(raw)

        assertTrue(redacted.contains("cookies=***"))
        assertTrue(redacted.contains("uniqId=123"))
        assertTrue(redacted.contains("HTTP=200"))
        assertTrue(redacted.contains("status=ok"))
        assertFalse(redacted.contains("secret_c2"))
        assertFalse(redacted.contains("secret_sg"))
        assertFalse(redacted.contains("secret_skt"))
        assertFalse(redacted.contains("tok_123"))
    }

    @Test
    fun redactsIndividualPlatformCredentialsAndPhones() {
        val raw =
            "genQr ok secret_key=pdd_sec_999 vt=jd_vt_888 csg=tb_csg_111 " +
                "phone=13800138000 mobile=13912345678 code=0"
        val redacted = LogRedact.redact(raw)

        assertTrue(redacted.contains("secret_key=***"))
        assertTrue(redacted.contains("vt=***"))
        assertTrue(redacted.contains("csg=***"))
        assertTrue(redacted.contains("phone=***"))
        assertTrue(redacted.contains("mobile=***"))
        assertTrue(redacted.contains("code=0"))
        assertFalse(redacted.contains("pdd_sec_999"))
        assertFalse(redacted.contains("jd_vt_888"))
        assertFalse(redacted.contains("tb_csg_111"))
        assertFalse(redacted.contains("13800138000"))
        assertFalse(redacted.contains("13912345678"))
    }

    @Test
    fun redactsHeadersAndJsonFieldsIncludingYjyAuthAndVt() {
        val raw = """
            YJY-Auth: Bearer sf-secret-jwt
            {"vt":"jd-captcha-vt","secret_key":"pdd-sec","verifyCode":482910,"status":200}
        """.trimIndent()
        val redacted = LogRedact.redact(raw)

        assertTrue(redacted.contains("YJY-Auth: ***"))
        assertTrue(redacted.contains("\"vt\":\"***\""))
        assertTrue(redacted.contains("\"secret_key\":\"***\""))
        assertTrue(redacted.contains("\"verifyCode\":***"))
        assertTrue(redacted.contains("\"status\":200"))
        assertFalse(redacted.contains("sf-secret-jwt"))
        assertFalse(redacted.contains("jd-captcha-vt"))
        assertFalse(redacted.contains("pdd-sec"))
        assertFalse(redacted.contains("482910"))
    }

    @Test
    fun redactIsIdempotent() {
        val raw = "cookies=a=1; cookie2=abc; _m_h5_tk=xyz secret_key=s1"
        val once = LogRedact.redact(raw)
        val twice = LogRedact.redact(once)
        assertEquals(once, twice)
    }
}
