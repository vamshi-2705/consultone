const mongoose = require("mongoose");

const erMessageSchema = new mongoose.Schema(
  {
    session_id: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "ErSession",
      required: true,
      index: true,
    },
    role: {
      type: String,
      enum: ["user", "assistant"],
      required: true,
    },
    content: {
      type: String,
      required: true,
    },
    agent: {
      type: String,
      enum: ["greeter", "watcher", "comforter", "commander", "nurse_callback"],
      default: "greeter",
    },
  },
  { timestamps: true }
);

const ErMessage = mongoose.model("ErMessage", erMessageSchema);

module.exports = ErMessage;
