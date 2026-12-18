package dev.selfhostit.tasks.widget

import android.app.Activity
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Bundle
import android.text.InputType
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import java.util.Locale

class WeightEntryActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val habitId = intent.getStringExtra("habit_id") ?: "weight-kg"
        val habitName = intent.getStringExtra("habit_name") ?: "Weight (kg)"
        val initialRaw = intent.getStringExtra("initial_value") ?: "70.00"
        val initialVal = initialRaw.toDoubleOrNull() ?: 70.0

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

        val title = TextView(this).apply {
            text = habitName
            textSize = 18f
            setTextColor(Color.BLACK)
        }

        val input = EditText(this).apply {
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL
            setText(String.format(Locale.US, "%.2f", initialVal))
            gravity = Gravity.CENTER_HORIZONTAL
            setTextColor(Color.BLACK)
        }

        fun step(delta: Double) {
            val cur = input.text.toString().toDoubleOrNull() ?: initialVal
            val next = (cur + delta).coerceIn(0.0, 500.0)
            input.setText(String.format(Locale.US, "%.2f", next))
        }

        val controls = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            addView(Button(this@WeightEntryActivity).apply {
                text = "−"
                setOnClickListener { step(-0.05) }
            })
            addView(input, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            addView(Button(this@WeightEntryActivity).apply {
                text = "+"
                setOnClickListener { step(0.05) }
            })
        }

        val saveBtn = Button(this).apply {
            text = "Save"
            setOnClickListener {
                val parsed = input.text.toString().trim().toDoubleOrNull()
                if (parsed != null && parsed in 0.0..500.0) {
                    val formatted = String.format(Locale.US, "%.2f", parsed)
                    val uri = Uri.parse(
                        "tasks://weight?id=${Uri.encode(habitId)}&value=${Uri.encode(formatted)}",
                    )
                    HomeWidgetBackgroundIntent.getBroadcast(this@WeightEntryActivity, uri).send()
                }
                finish()
            }
        }

        card.addView(title)
        card.addView(controls)
        card.addView(saveBtn)

        val lp = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER,
        )
        root.addView(card, lp)
        setContentView(root)
    }
}
