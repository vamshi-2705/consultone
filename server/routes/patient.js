const express = require("express");
const mongoose = require("mongoose");
const bcrypt = require("bcryptjs");
const Patient = require("../model/patientModel");
const Notification = require("../model/notificationModel");
const { createPatientToken, checkValidPatient } = require("../services/patientAuth.js");
const { DoctorModel } = require("../model/doctorModel.js")
const Consultation = require("../model/consultationModel")
const patientIssue = require("../model/patientIssueModel");
const { generateMaskedNumber } = require("../configuration/exotel.js");
const admin = require('../configuration/firebase.js');

const multer = require('multer')

const cloudinary = require("../configuration/cloudinary.js")
const streamifier = require("streamifier");// for clodinary
const { recordCareEvent } = require("../services/careLoopService");
const router = express.Router();
////
// Multer diskStorage---------------
// const storage = multer.diskStorage({
//   destination: function (req, file, cb) {
//     return cb(null,"./uploads/patient")///destination ,patient ka form kaha ja raha hai 
//   },
//   filename: function (req, file, cb) {
//     return cb(null,`${Date.now()}-${file.originalname}`);// name of the file
//   }
// })
// const upload=multer({storage:storage})
//---------------------------------

const storage = multer.memoryStorage();// ye RAM me store karta hai file ke binary form ko 
const upload = multer({
    storage,
    limits: { fileSize: 10 * 1024 * 1024 } // max size 10MB ho sakta hai 
});

// cloudinary building pipeline connection for uploading the file -->
const uploadToCloudinary = (buffer, folder) => {
    return new Promise((resolve, reject) => {
        const stream = cloudinary.uploader.upload_stream(//Open upload connection to Cloudinary inside this folder-->
            { folder, resource_type: "auto" },
            (error, result) => {
                if (result) resolve(result);
                else reject(error);
            }
        );

        streamifier.createReadStream(buffer).pipe(stream); //convert binary file data into readable stream and then send gradually to connected stream --^
    });
};

// signup of patient ---------->
router.route("/signup").post(async (req, res) => {
    try {
        const { name, email, password, phoneNo } = req.body || {};

        if (!name || !email || !password || !phoneNo) {
            return res.status(400).json({ error: "Please fill all required fields" });
        }
        if (String(password).length < 6) {
            return res.status(400).json({ error: "Password must be at least 6 characters" });
        }
        const normalizedEmail = String(email).toLowerCase().trim();
        const user = await Patient.findOne({ email: normalizedEmail });
        if (user) {
            return res.status(400).json({ error: "An account already exists with this email" });
        }
        const hashedpassword = await bcrypt.hash(String(password), 10);

        const newPatient = await Patient.create({
            name: String(name).trim(),
            email: normalizedEmail,
            password: hashedpassword,
            phoneNo: String(phoneNo).trim(),
        });
        const token = createPatientToken(newPatient);
        recordCareEvent({
            patientId: newPatient._id,
            eventType: "patient_registered",
            sourceModule: "system",
            actorId: String(newPatient._id),
            actorRole: "patient",
            title: "Patient Registered",
            description: `${newPatient.name} created a ConsultOne care account.`,
            severity: "info",
            idempotencyKey: `patient-reg:${newPatient._id}`,
        }).catch(() => {});
        return res.status(201).json({
            token,
            role: "patient",
            isDemo: Boolean(newPatient.is_demo),
        });
    } catch (error) {
        if (error && error.code === 11000) {
            return res.status(400).json({ error: "An account already exists with this email" });
        }
        console.error("Patient signup error:", error);
        return res.status(500).json({ error: "Signup failed" });
    }
});
// patient login -------->
router.route("/login").post(async (req, res) => {
    try {
        const { email, password } = req.body || {};
        if (!email || !password) {
            return res.status(400).json({ error: "Email and password are required" });
        }
        const normalizedEmail = String(email).toLowerCase().trim();
        const patient = await Patient.findOne({ email: normalizedEmail });
        if (!patient) {
            return res.status(401).json({ error: "Invalid email or password" });
        }
        const match = await bcrypt.compare(String(password), patient.password);
        if (!match) {
            return res.status(401).json({ error: "Invalid email or password" });
        }
        const token = createPatientToken(patient);
        return res.status(200).json({ token, role: "patient", isDemo: Boolean(patient.is_demo) });
    } catch (error) {
        console.error("Patient login error:", error);
        return res.status(500).json({ error: "Login failed" });
    }
});
// route for the consulation form -------->
//formsubmit by patient---------->
router.route("/form/:doc_id").post(checkValidPatient, upload.single("patientForm"), async (req, res) => {
    try {
        const { full_name, age, gender, contactNo, Problem, life_style, type } = req.body;
        const doctor_id = req.params.doc_id;
        if (!doctor_id) {
            return res.status(400).json({ error: "doctor id not given" });
        }
        const patient_id = req.patient.id;

        //------cloudinary code below ------------//
        let patientFileUrl;
        if (req.file) {
            if (!cloudinary.isCloudinaryConfigured) {
                return res.status(503).json({ error: "File upload service (Cloudinary) is not configured" });
            }
            const cloudResult = await uploadToCloudinary(req.file.buffer, "patient_uploads");
            patientFileUrl = cloudResult.secure_url;
        }
        //---------------------------------------//
        const con = await Consultation.create({
            full_name,
            age,
            gender,
            contactNo,
            type,
            Problem,
            life_style,
            patient_id,
            doctor_id,
            patientFileUrl,
            is_demo: Boolean(req.patient?.isDemo),
        });
        recordCareEvent({
            patientId: req.patient.id,
            consultationId: con._id,
            eventType: "consultation_created",
            sourceModule: "consultation",
            actorId: String(req.patient.id),
            actorRole: "patient",
            title: `Appointment Booked (${con.type === "emergency" ? "Emergency" : "Normal"})`,
            description: con.Problem || "Consultation requested",
            severity: con.type === "emergency" ? "high" : "info",
            payload: { doctorId: String(doctor_id), type: con.type },
            idempotencyKey: `consult-created:${con._id}`,
        }).catch(() => {});
        return res.status(200).json({ consultation: con });
    } catch (error) {
        console.error("Form submission error:", error);
        return res.status(500).json({ error: "Failed to submit consultation form" });
    }
});
// route for the user to see unresolved form ----------->
router.route("/unresolved").get(checkValidPatient, async (req, res) => {

    const patient_id = req.patient.id;
    const unResolveDocs = await Consultation.find({ patient_id, status: "pending" }).populate("doctor_id", "name speciality").sort({ createdAt: -1 });
    return res.json({ unResolveDocs });
})
// route for the user to see resolved form-------->
router.route("/resolved").get(checkValidPatient, async (req, res) => {
    const patient_id = req.patient.id;
    const ResolveDocs = await Consultation.find({ patient_id, status: "responded" }).populate("doctor_id", "name speciality").sort({ updatedAt: -1 });
    return res.json({ ResolveDocs })

})
// route to view the form (strictly scoped to authenticated patient) -------->
router.route("/showform/:id").get(checkValidPatient, async (req, res) => {
    try {
        const consultId = req.params.id;
        if (!mongoose.Types.ObjectId.isValid(consultId)) {
            return res.status(400).json({ error: "Invalid consultation ID" });
        }
        const fullform = await Consultation.findOne({
            _id: consultId,
            patient_id: req.patient.id,
        }).populate("doctor_id", "name speciality");

        if (!fullform) {
            return res.status(404).json({ error: "Consultation not found" });
        }

        return res.json({ full: fullform });
    } catch (error) {
        return res.status(500).json({ error: "Failed to load consultation details" });
    }
})
// route for calling a doctor ------------>
router.route("/emergency/masked/:consultId").get(checkValidPatient, async (req, res) => {
    try {
        const consultId = req.params.consultId;
        const patient_id = req.patient.id;

        const consultation = await Consultation.findOne({
            _id: consultId,
            patient_id: patient_id,
            type: "emergency"
        }).populate("doctor_id", "phone");

        if (!consultation) {
            return res.json({
                error: "Emergency case not found for this patient"
            });
        }

        // Get doctor's and patient's phone numbers
        const doctorPhone = consultation.doctor_id?.phone;
        const patientRecord = await Patient.findById(patient_id).select("phoneNo");
        const patientPhone = patientRecord?.phoneNo;

        if (!doctorPhone) {
            return res.json({
                error: "Doctor phone number not available",
                maskedNumber: "08045889186" // Fallback
            });
        }

        // Generate masked number using Exotel
        const result = await generateMaskedNumber(
            doctorPhone,
            patientPhone,
            process.env.EXOTEL_VIRTUAL_NUMBER || '08045889186'
        );

        return res.json({
            maskedNumber: result.maskedNumber,
            sessionId: result.sessionId,
            msg: "Use this masked number to call the doctor. Your privacy is protected."
        });
    } catch (error) {
        console.error('Error fetching masked number:', error);
        return res.status(500).json({
            error: "Failed to generate masked number",
            maskedNumber: "08045889186" // Fallback
        });
    }
});
router.route("/profile").get(checkValidPatient, async (req, res) => {
    try {
        const patient_id = req.patient.id;
        const fullPatientInfo = await Patient.findById(patient_id).select("-password -fcmToken");
        if (!fullPatientInfo) {
            return res.status(404).json({ error: "Patient not found" });
        }
        return res.json({ fullPatientInfo });
    } catch (error) {
        console.error('Error fetching patient profile:', error);
        return res.status(500).json({ error: "Failed to fetch profile" });
    }
})
// route to edit the profile --------->
router.route("/edit").post(checkValidPatient, async (req, res) => {
    const patient_id = req.patient.id;
    const { name, email, phoneNo } = req.body;
    const updated = await Patient.findByIdAndUpdate(patient_id, { name, email, phoneNo }, { new: true }).select("-password -fcmToken");
    return res.status(200).json({ patient: updated });
})
// route to get doctors by speciality -------->

// route to fetch admin notifications for patients -------->
router.route("/notifications").get(checkValidPatient, async (req, res) => {
    try {
        const notifications = await Notification.find().sort({ createdAt: -1 }).lean();
        return res.json({ notifications });
    } catch (error) {
        console.error("Error fetching notifications:", error);
        return res.status(500).json({ error: "Failed to fetch notifications" });
    }
});

// Save FCM token for patient
router.post("/fcm", checkValidPatient, async (req, res) => {
    try {
        const { fcmToken } = req.body;
        const patientId = req.patient.id;

        if (!fcmToken) {
            return res.status(400).json({ error: "fcmToken is required" });
        }

        await Patient.findByIdAndUpdate(patientId, { fcmToken });
        return res.json({ success: true, msg: "FCM token saved successfully" });
    } catch (error) {
        console.error("Error saving patient FCM token:", error);
        return res.status(500).json({ error: "Failed to save FCM token" });
    }
});

// route to get the patient issue
router.route("/problem").post(checkValidPatient, async (req, res) => {
    const { name, registrationID, problem } = req.body;
    const issue = await patientIssue.create({
        name, registrationID, problem,
    })
    return res.json({ issue });
})
router.route("/:speciality").get(checkValidPatient, async (req, res) => {
    try {
        const speciality = req.params.speciality;
        const isDemo = Boolean(req.patient?.isDemo);
        const docs = await DoctorModel.find({
            speciality,
            ...(isDemo ? { is_demo: true } : { is_demo: { $ne: true } }),
        }).select("-password -fcmToken");
        return res.json({ Doclist: docs });
    } catch (e) {
        console.error('Error fetching doctors by speciality:', e);
        return res.status(500).json({ error: 'Server error' });
    }
});

// route to request a video call via FCM ->
router.route("/request-video-call").post(checkValidPatient, async (req, res) => {
    try {
        const { doctorId, consultationId } = req.body;
        const patientDoc = await Patient.findById(req.patient.id).select("name");
        const patientName = patientDoc?.name || "A Patient";

        if (!doctorId || !consultationId) {
            return res.status(400).json({ error: "Doctor ID and Consultation ID are required" });
        }

        if (!admin.apps || admin.apps.length === 0) {
            return res.status(503).json({ error: "Push notification service (Firebase) is not configured on the server." });
        }

        const doctor = await DoctorModel.findById(doctorId);
        if (!doctor) {
            return res.status(404).json({ error: "Doctor not found" });
        }

        if (!doctor.fcmToken) {
            return res.status(400).json({ error: "Doctor is currently unavailable for video calls (No active device found)." });
        }

        // Use Jitsi instead of Google Meet to align with existing Patient UI
        const meetLink = `https://meet.jit.si/consultone-${consultationId}`;

        // Prepare FCM Payload
        const message = {
            token: doctor.fcmToken,
            notification: {
                title: "Incoming Video Call 📹",
                body: `${patientName} is requesting a video consultation. Tap to join!`,
            },
            data: {
                type: "video_call",
                meetLink: meetLink,
                callerName: patientName,
                patientId: req.patient.id.toString(),
            },
            android: {
                priority: "high",
                notification: {
                    sound: "default",
                    channelId: "video_call_channel", // Optional high priority channel
                }
            },
            apns: {
                payload: {
                    aps: {
                        sound: 'default'
                    }
                }
            }
        };

        // Send push notification via Firebase Admin
        const response = await admin.messaging().send(message);
        console.log("FCM Video Call request sent successfully:", response);

        return res.status(200).json({
            success: true,
            message: "Notification sent to doctor.",
            meetLink: meetLink
        });

    } catch (error) {
        console.error('Error sending video call request:', error);
        return res.status(500).json({ error: 'Failed to notify doctor for video call' });
    }
});

module.exports = router;