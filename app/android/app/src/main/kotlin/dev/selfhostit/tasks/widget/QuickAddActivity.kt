package dev.selfhostit.tasks.widget

import android.app.Activity
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import es.antonborri.home_widget.HomeWidgetBackgroundIntent

class QuickAddActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#66000000"))
            setOnClickListener { finish() }
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            val pad = (16 * resources.displayMetrics.density).toInt()
            setPadding(pad, pad, pad, pad)
            background = GradientDrawable().apply {
                setColor(Color.WHITE)
                cornerRadius = 20 * resources.displayMetrics.density
            }
            setOnClickListener { /* consume */ }
        }

        val titleLabel = TextView(this).apply {
            text = "New reminder"
            textSize = 16f
            setTextColor(Color.BLACK)
        }

        val input = EditText(this).apply {
            hint = "Pay rent tomorrow at 5pm"
            imeOptions = EditorInfo.IME_ACTION_DONE
            setSingleLine(true)
            setTextColor(Color.BLACK)
            setHintTextColor(Color.GRAY)
        }

        fun submit() {
            val text = input.text.toString().trim()
            if (text.isNotEmpty()) {
                val uri = Uri.parse("tasks://add?title=${Uri.encode(text)}")
                HomeWidgetBackgroundIntent.getBroadcast(this, uri).send()
            }
            finish()
        }

        input.setOnEditorActionListener { _, actionId, _ ->
            if (actionId == EditorInfo.IME_ACTION_DONE) {
                submit()
                true
            } else {
                false
            }
        }

        val saveBtn = Button(this).apply {
            text = "Save"
            setOnClickListener { submit() }
        }

        card.addView(titleLabel)
        card.addView(input)
        card.addView(saveBtn)

        val lp = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM,
        )
        root.addView(card, lp)
        setContentView(root)

        input.requestFocus()
        input.post {
            val imm = getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager
            imm.showSoftInput(input, InputMethodManager.SHOW_IMPLICIT)
        }
    }
}
