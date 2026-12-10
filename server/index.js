require("dotenv").config()
require("./configuration/firebase.js") // Initialize Firebase Admin
const express = require("express")
const app = express()
const handlehome = require("./routes/home.js")
const adminRoutes = require("./routes/admin.js")
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

const handlePatientRoute = require("./routes/patient.js")
const { doctorRouter } = require("./routes/doctor.js")
const nurseRoutes = require("./routes/nurse.js");
const erRoutes = require("./routes/er.js");
const intelligenceRoutes = require("./routes/intelligence.js");
const assistantRoutes = require("./routes/assistant.js");
const familyCareRoutes = require("./routes/familyCare.js");
const dischargeRoutes = require("./routes/discharge.js");
const newsRoute = require("./routes/news.js");
const handlePayment = require("./routes/payment.js")
const { ensureDefaultHospital } = require("./model/hospitalModel.js");
const { startErCronJobs } = require("./services/er/erCron.js");
const port = process.env.PORT || 5000;
const mongoose = require("mongoose");
const path = require("path");
const cors = require("cors");

app.use(cors());
app.set("view engine", "ejs");
app.set("views", path.resolve("./views"));

// Database connection (requires MONGODB_URI in environment)
const mongoUri = process.env.MONGODB_URI;
if (!mongoUri) {
    console.error("FATAL: MONGODB_URI is not set in server/.env");
    process.exit(1);
}

mongoose.connect(mongoUri)
    .then(async () => {
        console.log("MongoDB connected successfully");
        try {
            await ensureDefaultHospital();
            startErCronJobs();
        } catch (err) {
            console.error("Default hospital seed warning:", err.message);
        }
    })
    .catch((err) => {
        console.error("MongoDB connection error:", err.message);
        process.exit(1);
    });

app.get("/", (req, res) => {
    res.json({
        status: "ok",
        service: "ConsultOne API",
        dbConnected: mongoose.connection.readyState === 1,
    });
});

// route for the patient ---->
app.use("/patient", handlePatientRoute);
app.use("/doctor", doctorRouter);
app.use("/nurse", nurseRoutes);
app.use("/er", erRoutes);
app.use("/intelligence", intelligenceRoutes);
app.use("/assistant", assistantRoutes);
app.use("/family", familyCareRoutes);
app.use("/discharge", dischargeRoutes);
app.use("/home", handlehome);
app.use("/news", newsRoute);
app.use("/payment", handlePayment);
app.use("/admin", adminRoutes);
app.listen(port, () => {
    console.log("server started");
})
