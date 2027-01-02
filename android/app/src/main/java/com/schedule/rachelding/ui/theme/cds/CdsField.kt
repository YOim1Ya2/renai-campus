package com.schedule.rachelding.ui.theme.cds

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.schedule.rachelding.ui.theme.IsDark

/**
 * CDS 统一暖纸凹槽输入框（收口 ExpressField / MineField / CdsField）。
 *
 * - 固定单行高度 46dp，圆角 14dp，水平内边距 14dp；
 * - 浅色：#F2EFE8 凹槽底，未聚焦 0.6dp #E4DFD4，聚焦 1.2dp #1B1A18，光标 #1B1A18；
 * - 深色：#161614 凹槽底（深于 #1F1F1D 卡片），未聚焦 0.8dp 0x14FFFFFF，聚焦 1.2dp 0x66F2F0EB，光标 #F2F0EB；
 * - 运单号/手机号/验证码等数字类输入自动启用等宽数字（fontFeatureSettings = "tnum"）。
 */
@Composable
fun CdsField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    singleLine: Boolean = true,
    minLines: Int = 1,
    maxLines: Int = 1,
    tabularNums: Boolean = false,
) {
    val dark = IsDark
    var focused by remember { mutableStateOf(false) }

    val shape = RoundedCornerShape(14.dp)
    val bg = if (dark) Color(0xFF161614) else Color(0xFFF2EFE8)
    val borderWidth = when {
        focused -> 1.2.dp
        dark -> 0.8.dp
        else -> 0.6.dp
    }
    val borderColor = when {
        focused -> if (dark) Color(0x66F2F0EB) else Color(0xFF1B1A18)
        dark -> Color(0x14FFFFFF)
        else -> Color(0xFFE4DFD4)
    }
    val textColor = if (dark) Color(0xFFF2F0EB) else Color(0xFF1B1A18)
    val placeholderColor = if (dark) Color(0xFF78746D) else Color(0xFF96928A)
    val useTabular = tabularNums ||
        keyboardOptions.keyboardType == KeyboardType.Number ||
        keyboardOptions.keyboardType == KeyboardType.Phone ||
        keyboardOptions.keyboardType == KeyboardType.NumberPassword

    val heightMod = if (singleLine) Modifier.height(46.dp) else Modifier.heightIn(min = 46.dp)
    val padMod = if (singleLine) {
        Modifier.padding(horizontal = 14.dp)
    } else {
        Modifier.padding(horizontal = 14.dp, vertical = 10.dp)
    }

    Box(
        modifier
            .then(heightMod)
            .clip(shape)
            .background(bg)
            .border(borderWidth, borderColor, shape)
            .then(padMod),
        contentAlignment = Alignment.CenterStart,
    ) {
        if (value.isEmpty()) {
            Text(
                text = placeholder,
                fontSize = 14.sp,
                color = placeholderColor,
                maxLines = if (singleLine) 1 else maxLines,
                overflow = TextOverflow.Ellipsis,
            )
        }
        BasicTextField(
            value = value,
            onValueChange = onValueChange,
            singleLine = singleLine,
            minLines = minLines,
            maxLines = maxLines,
            enabled = enabled,
            keyboardOptions = keyboardOptions,
            keyboardActions = keyboardActions,
            visualTransformation = visualTransformation,
            textStyle = TextStyle(
                color = textColor,
                fontSize = 14.sp,
                fontFeatureSettings = if (useTabular) "tnum" else null,
            ),
            cursorBrush = SolidColor(textColor),
            modifier = Modifier
                .fillMaxWidth()
                .onFocusChanged { focused = it.isFocused },
        )
    }
}
